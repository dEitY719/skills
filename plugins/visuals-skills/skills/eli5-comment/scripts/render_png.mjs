#!/usr/bin/env node
// build_sheets.py 가 만든 HTML 에서 장(.sheet)마다 PNG 한 장을 찍는다.
//
//   node <스킬 폴더>/scripts/render_png.mjs OUT.html OUT_DIR [PREFIX]
//
// 결과: OUT_DIR/<PREFIX>-<장 id>.png (PREFIX 기본값 "eli5"). 종료 코드 0 성공, 2 사용법 오류,
// 3 playwright 또는 Chromium 이 없어 아무것도 찍지 않음(설치 방법을 출력한다).
//
// playwright 는 이 스킬에 들어 있지 않다. 찾는 순서:
//   1. 현재 작업 디렉터리(대상 저장소)의 node_modules/playwright
//   2. ELI5_PLAYWRIGHT_DIR 의 node_modules/playwright (임시 폴더에 따로 설치한 경우)
//   3. 전역 설치(npm root -g)
// 어디에도 없으면 한 번만 설치한다(대상 저장소는 건드리지 않음):
//   npm install --prefix <임시 폴더> playwright
//   npx --prefix <임시 폴더> playwright install chromium
//   ELI5_PLAYWRIGHT_DIR=<임시 폴더> node <스킬 폴더>/scripts/render_png.mjs ...
// 이미 있는 Chromium 을 쓰려면 ELI5_CHROME 에 실행 파일 경로를 준다.
import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";
import { existsSync, mkdirSync, readdirSync } from "node:fs";
import { homedir } from "node:os";
import { resolve, join } from "node:path";
import { pathToFileURL } from "node:url";

const [htmlPath, outDir, prefix = "eli5"] = process.argv.slice(2);
if (!htmlPath || !outDir) {
  console.error("사용법: node render_png.mjs OUT.html OUT_DIR [PREFIX]");
  process.exit(2);
}

function missing(what) {
  console.error(`[MISSING] ${what}
PNG 를 만들지 않았습니다(exit 3). 대상 저장소를 건드리지 않고 임시 폴더에 한 번 설치한 뒤 다시 실행하세요:
  npm install --prefix <임시 폴더> playwright
  npx --prefix <임시 폴더> playwright install chromium
  ELI5_PLAYWRIGHT_DIR=<임시 폴더> node render_png.mjs OUT.html OUT_DIR [PREFIX]
전역으로 설치해도 됩니다: npm install -g playwright && npx playwright install chromium`);
  process.exit(3);
}

function globalRoot() {
  try {
    return execFileSync("npm", ["root", "-g"], { encoding: "utf8" }).trim();
  } catch {
    return null;
  }
}

function loadPlaywright() {
  const roots = [join(process.cwd(), "node_modules")];
  if (process.env.ELI5_PLAYWRIGHT_DIR) roots.push(join(process.env.ELI5_PLAYWRIGHT_DIR, "node_modules"));
  const g = globalRoot();
  if (g) roots.push(g);
  for (const root of roots) {
    try {
      return createRequire(join(root, "noop.js"))(join(root, "playwright"));
    } catch {
      // 다음 후보
    }
  }
  return missing(`playwright 패키지(찾아본 곳: ${roots.join(", ")})`);
}

const { chromium } = loadPlaywright();

// playwright 버전에 맞는 브라우저가 없으면, ELI5_CHROME 또는 이미 받아 둔 다른 Chromium 을 쓴다.
function installedChromes() {
  const root = process.env.PLAYWRIGHT_BROWSERS_PATH || join(homedir(), ".cache", "ms-playwright");
  if (!existsSync(root)) return [];
  const found = [];
  for (const d of readdirSync(root).sort().reverse()) {
    for (const rel of [
      "chrome-linux64/chrome",
      "chrome-linux/chrome",
      "chrome-headless-shell-linux64/chrome-headless-shell",
    ]) {
      const p = join(root, d, rel);
      if (d.startsWith("chromium") && existsSync(p)) found.push(p);
    }
  }
  return found;
}

async function launch() {
  if (process.env.ELI5_CHROME) return chromium.launch({ executablePath: process.env.ELI5_CHROME });
  try {
    return await chromium.launch();
  } catch (err) {
    for (const p of installedChromes()) {
      try {
        const b = await chromium.launch({ executablePath: p });
        console.error(`(playwright 기본 브라우저가 없어 ${p} 를 씁니다)`);
        return b;
      } catch {
        // 다음 후보
      }
    }
    return missing(`Chromium 을 띄우지 못함: ${String(err.message).split("\n")[0]}`);
  }
}

mkdirSync(outDir, { recursive: true });
const browser = await launch();
try {
  const page = await browser.newPage({
    viewport: { width: 1240, height: 900 },
    deviceScaleFactor: 1,
  });
  await page.goto(pathToFileURL(resolve(htmlPath)).href);
  await page.waitForLoadState("networkidle");
  await page.evaluate(() => document.fonts.ready);
  const ids = await page.$$eval(".sheet", (els) => els.map((e) => e.id));
  for (const id of ids) {
    const out = join(outDir, `${prefix}-${id}.png`);
    const box = await page.locator(`#${id}`).boundingBox();
    await page.locator(`#${id}`).screenshot({ path: out });
    console.log(`${out}\t${Math.round(box.width)}x${Math.round(box.height)}`);
  }
} finally {
  await browser.close();
}
