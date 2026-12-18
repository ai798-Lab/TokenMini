#!/usr/bin/env node
/**
 * TokenMini 排行榜服务压力监控与飞书 CLI 告警脚本
 *
 * 采集内容（零重扫、低成本）：
 *   1. 实测 https://api.ai798lab.com/tokenmini/rankings (day / week / month) 延迟、状态码与快照新鲜度
 *   2. 只读点查 Tablestore `tokenmini_ranking_profiles` 中的 3 条快照行（__snapshot__:day/week/month），
 *      获取真实服务端重算耗时（recomputeDurationMs）、总上榜人数（activeProfiles）、各周期活跃人数与扫描行数
 *   3. 命中阈值时通过 `lark-cli im +messages-send --as bot --chat-id <oc_xxx>` 推送告警（带 60 分钟冷却防刷屏）
 *
 * 常用命令：
 *   node scripts/monitor-service-pressure.mjs --dry-run                 # 只采集打印，不发飞书
 *   node scripts/monitor-service-pressure.mjs --set-chat-id oc_xxx      # 绑定专属飞书群 ID
 *   node scripts/monitor-service-pressure.mjs --notify-always           # 立即发一条健康简报到专属群
 *   node scripts/monitor-service-pressure.mjs                           # 巡检模式：异常/里程碑告警，每天 09:30/21:30 发简报
 */
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { createRequire } from 'node:module'

const API_BASE = process.env.TOKENMINI_ZOPC_API_BASE || 'https://api.ai798lab.com'
const CONFIG_DIR = path.join(os.homedir(), '.config', 'tokenmini-monitor')
const CONFIG_FILE = path.join(CONFIG_DIR, 'config.json')
const STATE_FILE = path.join(CONFIG_DIR, 'state.json')
function firstExisting(candidates) {
  for (const p of candidates) {
    if (p && fs.existsSync(p)) return p
  }
  return candidates[0]
}

const DEFAULT_ENV_FILE = firstExisting([
  process.env.TOKENMINI_FC_ENV_FILE,
  path.join(os.homedir(), 'ai798-global-official', 'fc', 'zopc-paywall', '.env.local'),
  path.join(os.homedir(), 'ai798-global-official', '.env.local'),
])
const DEFAULT_TABLESTORE_PKG = firstExisting([
  process.env.TOKENMINI_TABLESTORE_PKG,
  path.join(os.homedir(), 'ai798-global-official', 'fc', 'zopc-paywall', 'node_modules', 'tablestore'),
])

const THRESHOLDS = {
  apiLatencyWarnMs: 1500,
  apiLatencyCritMs: 3000,
  slowConsecutiveRequired: 2,
  networkErrorConsecutiveRequired: 2,
  recomputeWarnMs: 2000,
  recomputeCritMs: 5000,
  snapshotStaleMinutes: 30,
  dailyRowsWarn: 15_000,
  activeUserMilestones: [300, 1000, 3000, 10_000],
  alertCooldownMs: 60 * 60 * 1000,
}

function readJsonSafe(file, fallback) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'))
  } catch {
    return fallback
  }
}

function writeJson(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true })
  fs.writeFileSync(file, JSON.stringify(data, null, 2) + '\n', { mode: 0o600 })
}

function loadEnv(filePath) {
  const out = {}
  if (!fs.existsSync(filePath)) return out
  for (const line of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
    const trimmed = line.trim()
    if (!trimmed || trimmed.startsWith('#')) continue
    const eq = trimmed.indexOf('=')
    if (eq <= 0) continue
    const key = trimmed.slice(0, eq).trim()
    let val = trimmed.slice(eq + 1).trim()
    if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
      val = val.slice(1, -1)
    }
    out[key] = val
  }
  return out
}

async function probeOnce(period, metric = 'tokens') {
  const url = `${API_BASE}/tokenmini/rankings?metric=${metric}&period=${period}`
  const start = Date.now()
  try {
    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), 10_000)
    const res = await fetch(url, { signal: controller.signal })
    clearTimeout(timer)
    const latencyMs = Date.now() - start
    const text = await res.text()
    let body = null
    try { body = JSON.parse(text) } catch {}
    const updatedAt = typeof body?.updatedAt === 'string' ? body.updatedAt : null
    const ageMinutes = updatedAt ? Math.max(0, Math.round((Date.now() - Date.parse(updatedAt)) / 60_000)) : null
    return {
      period,
      metric,
      ok: res.status === 200 && body?.ok === true,
      status: res.status,
      latencyMs,
      entries: Array.isArray(body?.entries) ? body.entries.length : 0,
      updatedAt,
      ageMinutes,
      refreshIntervalSeconds: typeof body?.refreshIntervalSeconds === 'number' ? body.refreshIntervalSeconds : null,
      error: res.status === 200 && body?.ok === true ? null : (body?.error || `http_${res.status}`),
    }
  } catch (err) {
    return {
      period,
      metric,
      ok: false,
      status: 0,
      latencyMs: Date.now() - start,
      entries: 0,
      updatedAt: null,
      ageMinutes: null,
      refreshIntervalSeconds: null,
      error: err instanceof Error ? err.message : String(err),
    }
  }
}

async function probeEndpoint(period, metric = 'tokens') {
  const first = await probeOnce(period, metric)
  // 若首包出现本机网络/DNS 超时（HTTP 0），等待 2 秒复测一次，过滤本机唤醒/切网瞬断。
  if (!first.ok && first.status === 0) {
    await new Promise((r) => setTimeout(r, 2000))
    const retry = await probeOnce(period, metric)
    return { ...retry, coldLatencyMs: null }
  }
  // 若首包命中 FC 按量冷启动或缓存过期重算导致延迟偏高，隔 250ms 复测一次热命中延迟，
  // 区分“空闲冷启动抖动”与“真实持续高延迟”，避免低流量时误报 P0。
  if (first.ok && first.latencyMs >= THRESHOLDS.apiLatencyWarnMs) {
    await new Promise((r) => setTimeout(r, 250))
    const warm = await probeOnce(period, metric)
    if (warm.ok) {
      return {
        ...warm,
        coldLatencyMs: first.latencyMs,
      }
    }
    return warm
  }
  return { ...first, coldLatencyMs: null }
}

function readAttr(row, name) {
  const list = row?.attributes ?? []
  const found = list.find((a) => a.columnName === name)
  if (!found) return undefined
  const v = found.columnValue
  if (v && typeof v === 'object' && typeof v.toNumber === 'function') return v.toNumber()
  return v
}

async function readTablestoreSnapshots() {
  if (!fs.existsSync(DEFAULT_TABLESTORE_PKG)) return { available: false, reason: 'tablestore_pkg_missing', snapshots: {} }
  const env = loadEnv(DEFAULT_ENV_FILE)
  const endpoint = process.env.TABLESTORE_ENDPOINT || env.TABLESTORE_ENDPOINT
  const instancename = process.env.TABLESTORE_INSTANCE || env.TABLESTORE_INSTANCE
  const accessKeyId = process.env.TABLESTORE_ACCESS_KEY_ID || env.TABLESTORE_ACCESS_KEY_ID
  const secretAccessKey = process.env.TABLESTORE_ACCESS_KEY_SECRET || env.TABLESTORE_ACCESS_KEY_SECRET
  if (!endpoint || !instancename || !accessKeyId || !secretAccessKey) {
    return { available: false, reason: 'tablestore_env_missing', snapshots: {} }
  }

  const req = createRequire(import.meta.url)
  const Ts = req(DEFAULT_TABLESTORE_PKG)
  const client = new Ts.Client({ endpoint, instancename, accessKeyId, secretAccessKey })

  const getRow = (key) => new Promise((resolve, reject) => {
    client.getRow({
      tableName: 'tokenmini_ranking_profiles',
      primaryKey: [{ user_ref: key }],
      maxVersions: 1,
    }, (err, data) => (err ? reject(err) : resolve(data?.row)))
  })

  const snapshots = {}
  for (const period of ['day', 'week', 'month']) {
    try {
      const row = await getRow(`__snapshot__:${period}`)
      if (row && Array.isArray(row.attributes) && row.attributes.length > 0) {
        const computedAt = Number(readAttr(row, 'computed_at') ?? 0)
        snapshots[period] = {
          periodStart: String(readAttr(row, 'period_start') ?? ''),
          computedAt,
          ageMinutes: computedAt > 0 ? Math.max(0, Math.round((Date.now() - computedAt) / 60_000)) : null,
          recomputeDurationMs: Number(readAttr(row, 'recompute_duration_ms') ?? 0),
          activeProfiles: Number(readAttr(row, 'active_profiles') ?? 0),
          activeUsers: Number(readAttr(row, 'active_users') ?? 0),
          dailyRowsScanned: Number(readAttr(row, 'daily_rows_scanned') ?? 0),
        }
      }
    } catch (err) {
      snapshots[period] = { error: err instanceof Error ? err.message : String(err) }
    }
  }
  return { available: true, instance: instancename, snapshots }
}

function shanghaiTimeParts(date = new Date()) {
  const shifted = new Date(date.getTime() + 8 * 60 * 60 * 1000)
  const y = shifted.getUTCFullYear()
  const m = String(shifted.getUTCMonth() + 1).padStart(2, '0')
  const d = String(shifted.getUTCDate()).padStart(2, '0')
  const hh = String(shifted.getUTCHours()).padStart(2, '0')
  const mm = String(shifted.getUTCMinutes()).padStart(2, '0')
  return { day: `${y}-${m}-${d}`, hhmm: `${hh}:${mm}`, hour: shifted.getUTCHours(), minute: shifted.getUTCMinutes() }
}

function evaluateHealth(probes, tsData, state) {
  const alerts = []
  let level = 'OK' // OK | WARN | CRIT
  const elevate = (next) => {
    if (next === 'CRIT') level = 'CRIT'
    else if (next === 'WARN' && level === 'OK') level = 'WARN'
  }

  let anyWarmSlow = false
  const slowDetails = []
  let maxSlowSeverity = null
  let anyNetworkError = false
  const networkErrors = []

  for (const p of probes) {
    if (!p.ok) {
      if (p.status === 0) {
        anyNetworkError = true
        networkErrors.push(`${p.period}：${p.error}（${p.latencyMs}ms）`)
      } else {
        elevate('CRIT')
        alerts.push(`[P0] /tokenmini/rankings (${p.period}) 异常：${p.error}（HTTP ${p.status}，${p.latencyMs}ms）`)
      }
      continue
    }
    if (p.latencyMs >= THRESHOLDS.apiLatencyCritMs) {
      anyWarmSlow = true
      maxSlowSeverity = 'CRIT'
      slowDetails.push(`${p.period} 热命中 ${p.latencyMs}ms（阈值 ${THRESHOLDS.apiLatencyCritMs}ms）`)
    } else if (p.latencyMs >= THRESHOLDS.apiLatencyWarnMs) {
      anyWarmSlow = true
      if (maxSlowSeverity !== 'CRIT') maxSlowSeverity = 'WARN'
      slowDetails.push(`${p.period} 热命中 ${p.latencyMs}ms（阈值 ${THRESHOLDS.apiLatencyWarnMs}ms）`)
    }
    if (p.ageMinutes !== null && p.ageMinutes > THRESHOLDS.snapshotStaleMinutes) {
      elevate('WARN')
      alerts.push(`[P1] ${p.period} 榜快照滞后 ${p.ageMinutes} 分钟（阈值 ${THRESHOLDS.snapshotStaleMinutes} 分钟）`)
    }
  }

  const nextConsecutiveNetworkErrors = anyNetworkError ? (state.consecutiveNetworkErrors || 0) + 1 : 0
  if (anyNetworkError && nextConsecutiveNetworkErrors >= THRESHOLDS.networkErrorConsecutiveRequired) {
    elevate('CRIT')
    alerts.push(`[P0] 连续 ${nextConsecutiveNetworkErrors} 次巡检无法连通接口（HTTP 0）：${networkErrors.join('；')}`)
  }

  const nextConsecutiveSlow = anyWarmSlow ? (state.consecutiveSlowRuns || 0) + 1 : 0
  if (anyWarmSlow && nextConsecutiveSlow >= THRESHOLDS.slowConsecutiveRequired) {
    elevate(maxSlowSeverity === 'CRIT' ? 'CRIT' : 'WARN')
    const tag = maxSlowSeverity === 'CRIT' ? '[P0]' : '[P1]'
    alerts.push(`${tag} 接口连续 ${nextConsecutiveSlow} 次巡检热命中偏慢：${slowDetails.join('；')}`)
  }

  const monthSnap = tsData.snapshots?.month
  const daySnap = tsData.snapshots?.day
  const activeProfiles = Math.max(
    daySnap?.activeProfiles ?? 0,
    tsData.snapshots?.week?.activeProfiles ?? 0,
    monthSnap?.activeProfiles ?? 0,
  )

  if (monthSnap && !monthSnap.error) {
    if (monthSnap.recomputeDurationMs >= THRESHOLDS.recomputeCritMs) {
      elevate('CRIT')
      alerts.push(`[P0] 月榜重算耗时 ${monthSnap.recomputeDurationMs}ms（建议立刻升级定时预计算或 Redis ZSET）`)
    } else if (monthSnap.recomputeDurationMs >= THRESHOLDS.recomputeWarnMs) {
      elevate('WARN')
      alerts.push(`[P1] 月榜重算耗时 ${monthSnap.recomputeDurationMs}ms（关注扩容）`)
    }
    if (monthSnap.dailyRowsScanned >= THRESHOLDS.dailyRowsWarn) {
      elevate('WARN')
      alerts.push(`[P1] 月榜扫描行数达 ${monthSnap.dailyRowsScanned} 行，建议开启独立定时预计算`)
    }
  }

  const notifiedMilestones = new Set(state.notifiedMilestones ?? [])
  const newMilestones = []
  for (const m of THRESHOLDS.activeUserMilestones) {
    if (activeProfiles >= m && !notifiedMilestones.has(m)) {
      elevate('WARN')
      newMilestones.push(m)
      alerts.push(`[容量里程碑] 排行榜注册用户数突破 ${m} 人（当前 ${activeProfiles} 人），建议评估下一档架构扩容`)
    }
  }

  return {
    level,
    alerts,
    activeProfiles,
    newMilestones,
    consecutiveSlowRuns: nextConsecutiveSlow,
    consecutiveNetworkErrors: nextConsecutiveNetworkErrors,
  }
}

function formatMarkdown(probes, tsData, evalResult, nowParts) {
  const badge = evalResult.level === 'CRIT'
    ? '🔴 TokenMini 服务严重告警'
    : evalResult.level === 'WARN'
      ? '🟠 TokenMini 服务压力提醒'
      : '🟢 TokenMini 排行榜服务运行正常'

  const lines = [
    `**${badge}**`,
    `时间：${nowParts.day} ${nowParts.hhmm} (UTC+8)`,
    `服务：\`${API_BASE}\``,
  ]

  if (evalResult.alerts.length > 0) {
    lines.push('', '**触发项**')
    for (const a of evalResult.alerts) lines.push(`- ${a}`)
  }

  lines.push('', '**接口探测（15 分钟快照缓存）**')
  for (const p of probes) {
    const fresh = p.ageMinutes === null ? '无快照时间戳' : `快照 ${p.ageMinutes} 分钟前`
    const coldNote = p.coldLatencyMs ? `（首包冷启动 ${p.coldLatencyMs}ms）` : ''
    lines.push(`- ${p.period}：HTTP ${p.status} · ${p.latencyMs}ms${coldNote} · 上榜 ${p.entries} 人 · ${fresh}`)
  }

  if (tsData.available) {
    const d = tsData.snapshots.day
    const w = tsData.snapshots.week
    const m = tsData.snapshots.month
    lines.push('', `**Tablestore 压力水位（${tsData.instance}）**`)
    lines.push(`- 累计加入用户：${evalResult.activeProfiles} 人`)
    if (d && !d.error) lines.push(`- 今日活跃：${d.activeUsers} 人 · 重算 ${d.recomputeDurationMs}ms · 扫 ${d.dailyRowsScanned} 行`)
    if (w && !w.error) lines.push(`- 本周活跃：${w.activeUsers} 人 · 重算 ${w.recomputeDurationMs}ms · 扫 ${w.dailyRowsScanned} 行`)
    if (m && !m.error) lines.push(`- 本月活跃：${m.activeUsers} 人 · 重算 ${m.recomputeDurationMs}ms · 扫 ${m.dailyRowsScanned} 行`)
  }

  return lines.join('\n')
}

function sendLarkMessage(chatId, markdown, idempotencyKey) {
  const args = [
    'im', '+messages-send',
    '--as', 'bot',
    '--chat-id', chatId,
    '--markdown', '-',
    '--format', 'json',
  ]
  if (idempotencyKey) args.push('--idempotency-key', idempotencyKey.slice(0, 50))
  const out = execFileSync('lark-cli', args, {
    input: markdown,
    encoding: 'utf8',
    timeout: 20_000,
  })
  const parsed = JSON.parse(out)
  if (!parsed?.ok) {
    throw new Error(`lark-cli send failed: ${parsed?.error?.message || out}`)
  }
  return parsed
}

async function main() {
  const argv = process.argv.slice(2)
  const dryRun = argv.includes('--dry-run')
  const notifyAlways = argv.includes('--notify-always')
  const setChatIdx = argv.indexOf('--set-chat-id')
  const config = readJsonSafe(CONFIG_FILE, {})

  if (setChatIdx >= 0) {
    const chatId = argv[setChatIdx + 1]
    if (!chatId || !chatId.startsWith('oc_')) {
      console.error('请提供合法的飞书群 chat_id（以 oc_ 开头）')
      process.exit(1)
    }
    config.chatId = chatId
    config.updatedAt = new Date().toISOString()
    writeJson(CONFIG_FILE, config)
    console.log(JSON.stringify({ ok: true, saved: CONFIG_FILE, chatId }))
    if (!notifyAlways && !dryRun) return
  }

  const state = readJsonSafe(STATE_FILE, { lastAlertAt: 0, lastDigestSlot: '', notifiedMilestones: [], consecutiveSlowRuns: 0 })
  // 串行探测：避免 3 个周期同时并发触发 FC 3 个按量冷启动容器。
  const probes = []
  for (const period of ['day', 'week', 'month']) {
    probes.push(await probeEndpoint(period, 'tokens'))
  }
  const tsData = await readTablestoreSnapshots()
  const nowParts = shanghaiTimeParts()
  const evalResult = evaluateHealth(probes, tsData, state)
  const markdown = formatMarkdown(probes, tsData, evalResult, nowParts)

  // 判断是否需要通知：手动强制 / 有告警且过冷却 / 每日 09:30 或 21:30 定时简报
  const nowMs = Date.now()
  const hasAlert = evalResult.alerts.length > 0
  const alertCooldownReady = nowMs - (state.lastAlertAt || 0) >= THRESHOLDS.alertCooldownMs
  const isMorningDigest = nowParts.hour === 9 && nowParts.minute >= 30 && nowParts.minute < 45
  const isEveningDigest = nowParts.hour === 21 && nowParts.minute >= 30 && nowParts.minute < 45
  const digestSlot = isMorningDigest ? `${nowParts.day}-0930` : isEveningDigest ? `${nowParts.day}-2130` : ''
  const shouldSendDigest = Boolean(digestSlot) && state.lastDigestSlot !== digestSlot
  const shouldNotify = notifyAlways || (hasAlert && alertCooldownReady) || shouldSendDigest

  const result = {
    ok: evalResult.level !== 'CRIT',
    level: evalResult.level,
    shouldNotify,
    chatIdConfigured: Boolean(config.chatId),
    probes,
    tablestore: tsData,
    alerts: evalResult.alerts,
  }

  if (dryRun) {
    console.log(JSON.stringify(result, null, 2))
    console.log('\n--- PREVIEW MARKDOWN ---\n' + markdown)
    return
  }

  if (shouldNotify) {
    if (!config.chatId) {
      console.error('未配置飞书群 chat_id，请先运行 --set-chat-id oc_xxx')
      console.log(JSON.stringify(result, null, 2))
      process.exitCode = 2
      return
    }
    const idemKey = `tm-mon-${nowParts.day}-${nowParts.hhmm.replace(':', '')}-${evalResult.level}`
    const sent = sendLarkMessage(config.chatId, markdown, idemKey)
    if (hasAlert) state.lastAlertAt = nowMs
    if (shouldSendDigest) state.lastDigestSlot = digestSlot
    if (evalResult.newMilestones.length > 0) {
      state.notifiedMilestones = [...new Set([...(state.notifiedMilestones ?? []), ...evalResult.newMilestones])]
    }
    state.lastRunAt = nowMs
    state.lastLevel = evalResult.level
    state.consecutiveSlowRuns = evalResult.consecutiveSlowRuns
    state.consecutiveNetworkErrors = evalResult.consecutiveNetworkErrors
    writeJson(STATE_FILE, state)
    console.log(JSON.stringify({ ...result, notified: true, messageId: sent?.data?.message_id ?? null }))
  } else {
    state.lastRunAt = nowMs
    state.lastLevel = evalResult.level
    state.consecutiveSlowRuns = evalResult.consecutiveSlowRuns
    state.consecutiveNetworkErrors = evalResult.consecutiveNetworkErrors
    writeJson(STATE_FILE, state)
    console.log(JSON.stringify({ ...result, notified: false }))
  }
}

main().catch((err) => {
  console.error('monitor-service-pressure failed:', err instanceof Error ? err.message : String(err))
  process.exitCode = 1
})
