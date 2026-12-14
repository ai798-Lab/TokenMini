const MAX_PNG_BYTES = 4 * 1024 * 1024;
const TARGET_SIZE = 512;

export interface CroppedPngResult {
  pngBase64: string;
  dataUrl: string;
  byteLength: number;
}

/**
 * Center-crops any browser-decodable local image file (PNG/JPG/WebP) to a 512×512 square PNG
 * using HTML Canvas and returns raw base64 suitable for `zopc_upload_custom_avatar`.
 */
export async function cropImageFileToSquare512Png(file: File): Promise<CroppedPngResult> {
  const img = await loadImageFromFile(file);
  const srcW = img.naturalWidth || img.width;
  const srcH = img.naturalHeight || img.height;
  const side = Math.min(srcW, srcH);

  if (side <= 0) {
    throw new Error('无法读取所选图片，请选择 PNG、JPG 或 WebP 文件');
  }

  const sx = Math.floor((srcW - side) / 2);
  const sy = Math.floor((srcH - side) / 2);

  const canvas = document.createElement('canvas');
  canvas.width = TARGET_SIZE;
  canvas.height = TARGET_SIZE;
  const ctx = canvas.getContext('2d');
  if (!ctx) {
    throw new Error('图片处理失败，请换一张图片重试');
  }

  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.clearRect(0, 0, TARGET_SIZE, TARGET_SIZE);
  ctx.drawImage(img, sx, sy, side, side, 0, 0, TARGET_SIZE, TARGET_SIZE);

  const dataUrl = canvas.toDataURL('image/png');
  const prefix = 'data:image/png;base64,';
  if (!dataUrl.startsWith(prefix)) {
    throw new Error('图片编码失败，请换一张图片重试');
  }

  const pngBase64 = dataUrl.slice(prefix.length);
  const approxBytes = Math.floor((pngBase64.length * 3) / 4);
  if (approxBytes > MAX_PNG_BYTES) {
    throw new Error('处理后的图片超过 4 MB 上限');
  }

  return {
    pngBase64,
    dataUrl,
    byteLength: approxBytes,
  };
}

function loadImageFromFile(file: File): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const objectUrl = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      URL.revokeObjectURL(objectUrl);
      resolve(img);
    };
    img.onerror = () => {
      URL.revokeObjectURL(objectUrl);
      reject(new Error('无法读取所选图片，请选择 PNG、JPG 或 WebP 文件'));
    };
    img.src = objectUrl;
  });
}
