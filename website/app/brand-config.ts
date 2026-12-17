export const sourceUrl = "https://github.com/ai798-Lab/TokenMini";
export const publicVersion = "0.18.1";
export const publicBuild = 34;
const downloadBase = `https://download.tokenmini.cc/releases/v${publicVersion}`;
const windowsFile = `TokenMini_${publicVersion}_x64-setup.exe`;
export const releaseUrl = `${downloadBase}/TokenMini-${publicVersion}.dmg`;
export const windowsUrl = `${downloadBase}/${windowsFile}`;
export const windowsChecksum = `${sourceUrl}/releases/download/v${publicVersion}/${windowsFile}.sha256`;

export const installers = {
  mac: { name: "macOS", format: "DMG", url: releaseUrl },
  windows: { name: "Windows", format: "EXE", url: windowsUrl },
};

export function preferredPlatform(userAgent: string): keyof typeof installers {
  return /\b(?:Windows|Win32|Win64)\b/i.test(userAgent) ? "windows" : "mac";
}
