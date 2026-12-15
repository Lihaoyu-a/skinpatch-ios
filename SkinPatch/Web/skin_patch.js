/* SkinPatch iOS 网页端换装引擎（与桌面版 skin_patch.py 同一套规则）
 * 由 Swift 通过 WKWebView.callAsyncJavaScript 调用 window.skinPatch(...)
 */
'use strict';

var SP_IMG_EXTS = ['.png', '.jpg', '.jpeg', '.webp', '.bmp', '.gif'];
var SP_DUP_EXTS = ['.png', '.jpg', '.jpeg', '.webp', '.bmp', '.gif', '.aiff', '.ogg', '.ini', '.cnd', '.pop', '.json', '.plist', '.css', '.til', '.txt'];
var SP_THEME_ALIASES = {
  'dark': 'dark', '暗黑': 'dark', '暗黑模式': 'dark', '深色': 'dark', '深色模式': 'dark', '夜间': 'dark', '夜间模式': 'dark', '黑夜': 'dark',
  'light': 'light', '日间': 'light', '日间模式': 'light', '浅色': 'light', '浅色模式': 'light', '白天': 'light', '亮色': 'light'
};
var SP_GROUPS = [
  ['26', '26a', '26y', '26ya'],
  ['9', '9a'],
  ['bh', 'bha'],
  ['123', '123a'],
  ['atb', 'axtb']
];
var SP_FORMATS = { '.png': 'PNG', '.jpg': 'JPEG', '.jpeg': 'JPEG', '.webp': 'WEBP', '.bmp': 'BMP', '.gif': 'GIF' };
var SP_DEFAULT_MAPPING_TEXT = "# 默认映射.txt —— 放在本工具目录，配一次长期有效（素材目录里的 映射.txt 优先）\n# 每行一条：导出文件名 => 包内目标（可写多个，用逗号或分号分隔）\n# 目标写文件名、主题内路径或 主题/res/... 都行。以 # 开头的行是注释。\n#\n# ========================= 中文角色名（按你的说明整理） =========================\n# —— 键盘/面板 ——\n26键面板.png => 26.png\n26键按压面板.png => 26a.png\n26键英文面板.png => 26y.png\n26键英文按压面板.png => 26ya.png\n9键面板.png => 9.png\n九宫格面板.png => 9.png\n9键按压面板.png => 9a.png\n九宫格按压面板.png => 9a.png\n123键盘面板.png => 123.png\n数字键盘面板.png => 123.png\n123键盘按压面板.png => 123a.png\n数字键盘按压面板.png => 123a.png\n符号面板.png => axmb.png\n手写.png => shouxie.png\n手写面板.png => shouxie.png\n笔画面板.png => bh.png\n笔画按压面板.png => bha.png\n\n# —— 顶栏 ——\n顶栏.png => abj.png\n顶栏图标.png => dltb.png\n文字.png => qj.png\n\n# —— 按键反馈/漂浮 ——\n按压图标.png => atb.png\n按压弹出图标.png => atb.png\n漂浮物.png => axtb.png\n按压漂浮物.png => axtb.png\n光波.png => aguangbo.png, guangbo.png\n按压光波.png => aguangbo.png, guangbo.png\n\n# —— 预览图（会同时换包根 demo.png 和 dark/light 的 demo.png）——\n预览图.png => demo.png\n\n# —— 音效：苹果 aiff / 安卓 ogg（苹果底包也要把 ogg 一起换掉）——\n苹果按键音.aiff => aj.aiff\n按键音.aiff => aj.aiff\n26键按键音.aiff => aj.aiff\n删除空格键.aiff => ajgn.aiff\n删除键音效.aiff => ajgn.aiff\n回车键.aiff => ajhc.aiff\n回车音效.aiff => ajhc.aiff\n苹果按键音.ogg => aj.ogg\n按键音.ogg => aj.ogg\n26键按键音.ogg => aj.ogg\n删除空格键.ogg => ajgn.ogg\n删除键音效.ogg => ajgn.ogg\n回车键.ogg => ajhc.ogg\n回车音效.ogg => ajhc.ogg\n\n# 也可以直接写包内原名，或用中文名映射到多个目标：\n# 我的前景.png      => qj.png\n# 我的26键.png      => 26.png, 26a.png\n# 我的按键音.ogg    => aj.ogg\n";

/* ---------------- 基础工具 ---------------- */
function spDecodeZipName(bytes) {
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  } catch (e) {
    try {
      return new TextDecoder('gb18030').decode(bytes);
    } catch (e2) {
      return new TextDecoder('utf-8').decode(bytes);
    }
  }
}
function spFixZipHeaders(u8) {
  // 修正 JSZip 3.x 默认输出的 ZIP 头（extract_version=10 违反 DEFLATE 规范、缺 UTF-8 标志位、目录属性）
  // 使输出头与原版 iOS .bdi 完全对齐：文件 (sys=0, ver=20, comp=8, flag=0x0800, ext=0)，目录 (sys=0, ver=10, comp=0, flag=0x0800, ext=0)
  var dv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  var len = u8.byteLength;
  var eocd = -1;
  var minOff = Math.max(0, len - 65557);
  for (var p = len - 22; p >= minOff; p--) {
    if (dv.getUint32(p, true) === 0x06054b50) { eocd = p; break; }
  }
  if (eocd < 0) return u8;
  var cdCount = dv.getUint16(eocd + 10, true);
  var cdOffset = dv.getUint32(eocd + 16, true);
  var pos = cdOffset;
  for (var i = 0; i < cdCount && pos + 46 <= eocd; i++) {
    if (dv.getUint32(pos, true) !== 0x02014b50) break;
    var comp = dv.getUint16(pos + 10, true);
    var nameLen = dv.getUint16(pos + 28, true);
    var extraLen = dv.getUint16(pos + 30, true);
    var commentLen = dv.getUint16(pos + 32, true);
    var lhOff = dv.getUint32(pos + 42, true);
    var verNeed = comp === 8 ? 20 : 10;
    var flag = dv.getUint16(pos + 8, true) | 0x0800;
    dv.setUint16(pos + 4, 20, true);        // version made by: 20 (DOS/2.0)
    dv.setUint16(pos + 6, verNeed, true);   // version needed to extract
    dv.setUint16(pos + 8, flag, true);      // UTF-8 flag
    dv.setUint32(pos + 38, 0, true);        // external_attr = 0 (与原包.bdi一致)
    if (lhOff + 30 <= cdOffset && dv.getUint32(lhOff, true) === 0x04034b50) {
      dv.setUint16(lhOff + 4, verNeed, true);
      dv.setUint16(lhOff + 6, dv.getUint16(lhOff + 6, true) | 0x0800, true);
    }
    pos += 46 + nameLen + extraLen + commentLen;
  }
  return u8;
}
function spB64ToBytes(b64) {
  var bin = atob(b64), n = bin.length, out = new Uint8Array(n);
  for (var i = 0; i < n; i++) out[i] = bin.charCodeAt(i);
  return out;
}
function spBytesToB64(bytes) {
  var s = '', chunk = 0x8000;
  for (var i = 0; i < bytes.length; i += chunk) {
    s += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
  }
  return btoa(s);
}
function spBase(p) { var i = p.lastIndexOf('/'); return i < 0 ? p : p.slice(i + 1); }
function spDir(p) { var i = p.lastIndexOf('/'); return i < 0 ? '' : p.slice(0, i); }
function spExt(p) { var b = spBase(p), i = b.lastIndexOf('.'); return i <= 0 ? '' : b.slice(i).toLowerCase(); }
function spSplitExt(b) { var i = b.lastIndexOf('.'); return i <= 0 ? [b, ''] : [b.slice(0, i), b.slice(i)]; }
function spIsImgExt(ext) { return SP_IMG_EXTS.indexOf(ext.toLowerCase()) >= 0; }

function spCleanExportName(rel) {
  var parts = rel.replace(/\\/g, '/').split('/');
  var b = parts[parts.length - 1];
  var se = spSplitExt(b), stem = se[0].trim(), ext = se[1];
  var extL = ext.toLowerCase();
  // 循环去掉重名后缀以及 iPhone 常见的双扩展名（如 26.png.PNG、26 (1).png.PNG）
  for (var pass = 0; pass < 4; pass++) {
    var prev = stem;
    stem = stem.replace(/\s*[\(（]\s*\d+\s*[\)）]\s*$/, '');
    stem = stem.replace(/\s+copy\s*$/i, '');
    stem = stem.replace(/\s*副本\s*$/, '');
    stem = stem.trim();
    if (SP_DUP_EXTS.indexOf(extL) >= 0) {
      var sub = spSplitExt(stem);
      if (sub[0] && SP_DUP_EXTS.indexOf(sub[1].toLowerCase()) >= 0) {
        stem = sub[0].trim();
      }
    }
    if (stem === prev) break;
  }
  stem = stem.trim() || se[0];
  parts[parts.length - 1] = stem + ext;
  return parts.join('/');
}

function spMapThemeAlias(seg, themeNames) {
  if (!seg) return null;
  var low = seg.toLowerCase();
  if (themeNames.has(seg)) return seg;
  if (themeNames.has(low)) return low;
  var mapped = SP_THEME_ALIASES[low] || SP_THEME_ALIASES[seg];
  if (mapped && themeNames.has(mapped)) return mapped;
  return null;
}

function spSplitThemePrefix(rel, themeNames) {
  var parts = rel.replace(/\\/g, '/').split('/').filter(function (p) { return p && p !== '.' && p !== '..'; });
  var theme = null;
  if (parts.length) {
    var m0 = spMapThemeAlias(parts[0], themeNames);
    if (m0) { theme = m0; parts.shift(); }
  }
  if (parts.length && parts[0].toLowerCase() === 'skin') {
    parts.shift();
    if (parts.length && theme === null) {
      var m1 = spMapThemeAlias(parts[0], themeNames);
      if (m1) { theme = m1; parts.shift(); }
    }
    if (parts.length && parts[0].toLowerCase() === 'skin') parts.shift();
  }
  if (parts.length && theme === null) {
    var m2 = spMapThemeAlias(parts[0], themeNames);
    if (m2) { theme = m2; parts.shift(); }
  }
  return [theme, parts.join('/')];
}

function spParseMappingText(text) {
  var mp = {};
  if (!text) return mp;
  text = text.replace(/^\uFEFF/, '');
  var lines = text.split(/\r?\n/);
  for (var li = 0; li < lines.length; li++) {
    var s = lines[li].trim();
    if (!s || s.charAt(0) === '#') continue;
    var src, tgts, i = s.indexOf('=>');
    if (i >= 0) { src = s.slice(0, i); tgts = s.slice(i + 2); }
    else { var j = s.indexOf('='); if (j < 0) continue; src = s.slice(0, j); tgts = s.slice(j + 1); }
    src = src.trim().replace(/\\/g, '/');
    if (!src) continue;
    var list = tgts.split(/[;,，；]/).map(function (x) { return x.trim().replace(/\\/g, '/'); }).filter(function (x) { return !!x; });
    if (!list.length) continue;
    if (!mp[src]) mp[src] = [];
    for (var k = 0; k < list.length; k++) mp[src].push(list[k]);
  }
  return mp;
}

/* ---------------- 包结构 ---------------- */
async function spParsePackage(baseBytes) {
  var zip = await JSZip.loadAsync(baseBytes);
  var entries = zip.files;
  var names = Object.keys(entries);
  var files = names.filter(function (n) { return !entries[n].dir; });
  var fileSet = new Set(files);
  var themes = [];
  var usedNames = {};
  for (var i = 0; i < files.length; i++) {
    var n = files[i];
    if (spBase(n) !== 'Info.txt') continue;
    var d = n.slice(0, n.length - 'Info.txt'.length); // 以 / 结尾或空
    var hasRes = files.some(function (f) { return f.indexOf(d + 'res/') === 0; });
    if (!hasRes) continue;
    var parts = d.split('/').filter(function (p) { return !!p; });
    if (!parts.length) continue;
    var nm = null;
    for (var j = parts.length - 1; j >= 0; j--) { if (parts[j] === 'dark' || parts[j] === 'light') { nm = parts[j]; break; } }
    if (!nm) nm = parts[parts.length - 1];
    if (usedNames[nm]) nm = nm + '#' + (themes.length + 1);
    usedNames[nm] = true;
    var es = new Set();
    for (var k = 0; k < files.length; k++) {
      if (files[k].indexOf(d) === 0) es.add(files[k].slice(d.length));
    }
    themes.push({ name: nm, root: d, entries: es });
  }
  var themeRoots = new Set(themes.map(function (t) { return t.root; }));
  var topInfo = null;
  for (var a = 0; a < files.length; a++) {
    if (spBase(files[a]) !== 'Info.txt') continue;
    var dd = files[a].slice(0, files[a].length - 'Info.txt'.length);
    if (themeRoots.has(dd)) continue;
    if (topInfo === null || files[a].split('/').length < topInfo.split('/').length) topInfo = files[a];
  }
  var topDemo = null;
  if (topInfo) {
    var td = topInfo.indexOf('/') >= 0 ? topInfo.slice(0, topInfo.lastIndexOf('/') + 1) : '';
    if (fileSet.has(td + 'demo.png')) topDemo = td + 'demo.png';
  }
  return { zip: zip, entries: entries, names: names, files: files, themes: themes, topInfo: topInfo, topDemo: topDemo };
}

function spMatchInner(theme, inner) {
  if (!inner) return [];
  if (theme.entries.has(inner)) return [inner];
  if (inner.indexOf('/') < 0 && theme.entries.has('res/' + inner)) return ['res/' + inner];
  var base = spBase(inner).toLowerCase();
  var exact = [];
  theme.entries.forEach(function (e) { if (spBase(e).toLowerCase() === base) exact.push(e); });
  if (exact.length) {
    var inRes = exact.filter(function (e) { return e.indexOf('res/') === 0; });
    return (inRes.length ? inRes : exact).sort();
  }
  // 无扩展名的短名，或图片扩展名不同（导出 jpg 换 png 等）时按 stem 匹配 res 图片
  var sbase = spBase(inner);
  var se = spSplitExt(sbase);
  if (sbase.indexOf('.') < 0 || spIsImgExt(se[1])) {
    var st = se[0].toLowerCase();
    var cands = [];
    theme.entries.forEach(function (e) {
      if (e.indexOf('res/') !== 0) return;
      var eb = spBase(e), ee = spSplitExt(eb);
      if (ee[0].toLowerCase() === st && spIsImgExt(ee[1])) cands.push(e);
    });
    if (cands.length) return cands.sort();
  }
  return [];
}

/* ---------------- 图片 ---------------- */
function spPngSize(bytes) {
  if (bytes.length >= 24 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) {
    var dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    return [dv.getUint32(16), dv.getUint32(20)];
  }
  return null;
}
function spSniffFormat(b) {
  if (b.length >= 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4E && b[3] === 0x47) return 'PNG';
  if (b.length >= 3 && b[0] === 0xFF && b[1] === 0xD8) return 'JPEG';
  if (b.length >= 6 && b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46) return 'GIF';
  if (b.length >= 12 && b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 &&
      b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50) return 'WEBP';
  if (b.length >= 2 && b[0] === 0x42 && b[1] === 0x4D) return 'BMP';
  return '';
}
function spLoadImage(bytes) {
  var blob = new Blob([bytes]);
  if (typeof createImageBitmap === 'function') {
    return createImageBitmap(blob).then(function (bmp) {
      return { source: bmp, width: bmp.width, height: bmp.height, close: function () { try { bmp.close(); } catch (e) {} } };
    }, function () { return spLoadImageEl(blob); });
  }
  return spLoadImageEl(blob);
}
function spLoadImageEl(blob) {
  return new Promise(function (resolve, reject) {
    var url = URL.createObjectURL(blob);
    var el = new Image();
    el.onload = function () {
      resolve({
        source: el, width: el.naturalWidth, height: el.naturalHeight,
        close: function () { URL.revokeObjectURL(url); }
      });
    };
    el.onerror = function () { URL.revokeObjectURL(url); reject(new Error('decode failed')); };
    el.src = url;
  });
}
async function spPrepareBytes(srcName, srcBytes, full, pkg, fit, warnings) {
  var ext = spExt(full);
  if (!spIsImgExt(ext)) return { bytes: srcBytes, note: '' };
  var targetFmt = SP_FORMATS[ext] || 'PNG';
  var srcFmt = spSniffFormat(srcBytes);
  var oldSize = null;
  var baseFile = pkg.zip.files[full];
  if (baseFile) {
    try {
      var baseBytes = await baseFile.async('uint8array');
      oldSize = spPngSize(baseBytes);
      if (!oldSize) {
        try { var o = await spLoadImage(baseBytes); oldSize = [o.width, o.height]; o.close(); } catch (e2) {}
      }
    } catch (e3) {}
  }
  var srcSize = spPngSize(srcBytes);
  // 快速通道：PNG 且尺寸相同、格式相同 → 直接用原字节，无需解码
  if (srcSize && oldSize && srcFmt === targetFmt && srcSize[0] === oldSize[0] && srcSize[1] === oldSize[1]) {
    return { bytes: srcBytes, note: '' };
  }
  var im;
  try { im = await spLoadImage(srcBytes); }
  catch (e) { warnings.push(srcName + ' 不是可读图片，按原字节写入'); return { bytes: srcBytes, note: '' }; }
  if (!oldSize) oldSize = [im.width, im.height];
  var sameFormat = srcFmt === targetFmt;
  var sameSize = im.width === oldSize[0] && im.height === oldSize[1];
  if (sameSize && sameFormat) { im.close(); return { bytes: srcBytes, note: '' }; }
  var notes = [];
  if (!sameSize) {
    if (fit) notes.push('尺寸 ' + im.width + 'x' + im.height + ' → ' + oldSize[0] + 'x' + oldSize[1]);
    else warnings.push(full + ' 尺寸与底包不一致（已关闭缩放，原样写入尺寸）');
  }
  if (!sameFormat) notes.push((srcFmt || '未知') + ' → ' + targetFmt);
  var cw = fit ? oldSize[0] : im.width;
  var ch = fit ? oldSize[1] : im.height;
  var outBytes;
  try {
    var canvas = document.createElement('canvas');
    canvas.width = cw; canvas.height = ch;
    var ctx = canvas.getContext('2d');
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.clearRect(0, 0, cw, ch);
    ctx.drawImage(im.source, 0, 0, cw, ch);
    var mime = targetFmt === 'JPEG' ? 'image/jpeg' : targetFmt === 'WEBP' ? 'image/webp' : targetFmt === 'BMP' ? 'image/bmp' : 'image/png';
    var blob = await new Promise(function (resolve) { canvas.toBlob(resolve, mime, 0.95); });
    if (!blob) throw new Error('encode failed');
    outBytes = new Uint8Array(await blob.arrayBuffer());
  } catch (e) {
    warnings.push(srcName + ' 图片转换失败（' + e.message + '），按原字节写入');
    outBytes = srcBytes; notes = [];
  } finally { im.close(); }
  return { bytes: outBytes, note: notes.join('，') };
}

/* ---------------- 主流程 ---------------- */
async function skinPatch(baseName, baseB64, assets, options) {
  options = options || {};
  var log = [];
  var actions = [];
  var warnings = [];
  var matched = 0;

  var baseBytes = spB64ToBytes(baseB64);
  var pkg = await spParsePackage(baseBytes);
  var themeNames = new Set(pkg.themes.map(function (t) { return t.name; }));
  var scope = options.scope || 'all';
  var fit = options.fit !== false;
  var sync = !!options.sync;
  var groups = SP_GROUPS.map(function (g) { return g.map(function (s) { return String(s).toLowerCase(); }); });

  // 支持直接传入素材 .zip 压缩包（例如在“文件”App 里压缩整个素材文件夹后导入）
  // 如果某一项带 themeHint（如 'dark' 或 'light'），展开后自动加上对应主题前缀（不覆盖已显式指定主题的文件）
  function applyThemeHint(relPath, hint) {
    if (!hint) return relPath;
    var sp = spSplitThemePrefix(relPath, themeNames);
    if (sp[0]) return relPath;
    return hint + '/' + relPath;
  }
  var expandedAssets = [];
  for (var zi = 0; zi < assets.length; zi++) {
    var item = assets[zi];
    var itemHint = (item && item.themeHint) ? String(item.themeHint) : '';
    var isZipItem = item && (item.isZip === true || item.isZip === '1' || spExt(item.rel || '') === '.zip');
    if (!isZipItem) {
      expandedAssets.push({ rel: applyThemeHint(item.rel, itemHint), b64: item.b64, _order: itemHint === 'dark' ? 1 : 0 });
      continue;
    }
    try {
      var azip = await JSZip.loadAsync(spB64ToBytes(item.b64), { decodeFileName: spDecodeZipName });
      var rawEntries = [];
      var znames = Object.keys(azip.files);
      for (var zk = 0; zk < znames.length; zk++) {
        var zn = znames[zk];
        var ze = azip.files[zn];
        if (!ze || ze.dir) continue;
        var norm = zn.replace(/\\/g, '/').replace(/^\/+/, '');
        if (!norm) continue;
        var segs = norm.split('/');
        var skip = false;
        for (var zs = 0; zs < segs.length; zs++) {
          if (segs[zs] === '__MACOSX' || segs[zs].charAt(0) === '.') { skip = true; break; }
        }
        if (skip) continue;
        rawEntries.push({ norm: norm, entry: ze });
      }
      // 如果压缩包里所有文件都在同一个外层文件夹下（可剥离多层，遇到 dark/light/暗黑/日间/skin 停止），自动剥离外壳目录
      var stripped = rawEntries.map(function (re) { return { norm: re.norm, entry: re.entry }; });
      while (stripped.length > 0) {
        var firstParts = stripped[0].norm.split('/');
        if (firstParts.length <= 1) break;
        var candTop = firstParts[0];
        var candLow = candTop.toLowerCase();
        if (spMapThemeAlias(candTop, themeNames) || candLow === 'skin') break;
        var allSame = stripped.every(function (re) { return re.norm.indexOf(candTop + '/') === 0; });
        if (!allSame) break;
        stripped = stripped.map(function (re) { return { norm: re.norm.slice(candTop.length + 1), entry: re.entry }; });
      }
      for (var zr = 0; zr < stripped.length; zr++) {
        var u8 = await stripped[zr].entry.async('uint8array');
        expandedAssets.push({ rel: applyThemeHint(stripped[zr].norm, itemHint), b64: spBytesToB64(u8), _order: itemHint === 'dark' ? 1 : 0 });
      }
      log.push('已解压素材压缩包' + (itemHint ? '（' + (itemHint === 'dark' ? '暗黑' : '日间') + '）' : '') + '：' + item.rel + '（内含 ' + stripped.length + ' 个文件）');
    } catch (zeErr) {
      warnings.push('解压素材包失败：' + item.rel + '（' + (zeErr && zeErr.message ? zeErr.message : String(zeErr)) + '）');
    }
  }
  assets = expandedAssets;

  var mapping = spParseMappingText(SP_DEFAULT_MAPPING_TEXT);
  for (var mi = 0; mi < assets.length; mi++) {
    if (spBase(assets[mi].rel) === '映射.txt') {
      var mt = new TextDecoder('utf-8').decode(spB64ToBytes(assets[mi].b64));
      var extra = spParseMappingText(mt);
      for (var mk in extra) { if (Object.prototype.hasOwnProperty.call(extra, mk)) mapping[mk] = extra[mk]; }
      break;
    }
  }

  function themeByName(nm) {
    for (var i = 0; i < pkg.themes.length; i++) if (pkg.themes[i].name === nm) return pkg.themes[i];
    return null;
  }
  function targetThemes(hint) {
    if (hint) { var t = themeByName(hint); return t ? [t] : []; }
    if (scope === 'all' || !scope) return pkg.themes;
    var t2 = themeByName(scope);
    return t2 ? [t2] : [];
  }
  function allThemesSelected() { return scope === 'all' || !scope; }
  function expandSync(theme, inner) {
    var out = {};
    out[inner] = true;
    if (!sync) return Object.keys(out);
    var d = spDir(inner), base = spBase(inner), se = spSplitExt(base);
    var stemL = se[0].toLowerCase(), extL = se[1].toLowerCase();
    var grp = null;
    for (var i = 0; i < groups.length; i++) if (groups[i].indexOf(stemL) >= 0) { grp = groups[i]; break; }
    if (!grp) return Object.keys(out);
    theme.entries.forEach(function (e) {
      if (spDir(e) !== d) return;
      var xb = spBase(e), xe = spSplitExt(xb);
      if (xe[1].toLowerCase() === extL && grp.indexOf(xe[0].toLowerCase()) >= 0) out[e] = true;
    });
    return Object.keys(out).sort();
  }
  function keyOf(tg) { return tg.theme + '/' + tg.inner; }
  function targetsForSpec(spec, useSync, fallbackHint) {
    var sp = spSplitThemePrefix(spec, themeNames);
    var hint = sp[0] || fallbackHint || null, inner = sp[1];
    var map = {};
    targetThemes(hint).forEach(function (theme) {
      spMatchInner(theme, inner).forEach(function (found) {
        var exs = useSync ? expandSync(theme, found) : [found];
        exs.forEach(function (ex) { map[theme.name + '/' + ex] = { theme: theme.name, inner: ex }; });
      });
    });
    return [Object.keys(map).map(function (k) { return map[k]; }), hint];
  }
  function resolveAsset(rel, useSync) {
    var cleaned = spCleanExportName(rel);
    var relHint = spSplitThemePrefix(cleaned, themeNames)[0];
    var names = [rel, cleaned];
    var bases = names.map(spBase);
    var pkgDemo = allThemesSelected() ? pkg.topDemo : null;
    var specs = null;
    for (var i = 0; i < names.length; i++) { if (mapping[names[i]]) { specs = mapping[names[i]]; break; } }
    if (!specs) for (var j = 0; j < bases.length; j++) {
      if (mapping[bases[j]]) { specs = mapping[bases[j]]; break; }
      var bLow = bases[j].toLowerCase();
      if (mapping[bLow]) { specs = mapping[bLow]; break; }
    }
    if (!specs) {
      for (var j2 = 0; j2 < bases.length; j2++) {
        var bse = spSplitExt(bases[j2]);
        if (spIsImgExt(bse[1]) && mapping[bse[0] + '.png']) {
          specs = mapping[bse[0] + '.png'];
          break;
        }
      }
    }
    if (specs) {
      var out = {}, wantTop = false;
      for (var s = 0; s < specs.length; s++) {
        var ts = targetsForSpec(specs[s], useSync, relHint), tgs = ts[0], hint = ts[1];
        for (var t = 0; t < tgs.length; t++) {
          out[keyOf(tgs[t])] = tgs[t];
          if (hint === null && pkgDemo && spBase(tgs[t].inner) === 'demo.png') wantTop = true;
        }
      }
      if (wantTop) out['__pkg__/demo.png'] = { theme: '__pkg__', inner: 'demo.png' };
      return Object.keys(out).map(function (k) { return out[k]; });
    }
    var tried = {};
    for (var n = 0; n < names.length; n++) {
      var cand = names[n];
      if (tried[cand]) continue;
      tried[cand] = true;
      var sp2 = spSplitThemePrefix(cand, themeNames), hint2 = sp2[0], inner2 = sp2[1];
      if (hint2 && !themeNames.has(hint2)) continue;
      var map2 = {}, wantTop2 = false;
      var themes2 = targetThemes(hint2);
      for (var ti = 0; ti < themes2.length; ti++) {
        var theme = themes2[ti];
        var founds = spMatchInner(theme, inner2);
        for (var f = 0; f < founds.length; f++) {
          var exs = useSync ? expandSync(theme, founds[f]) : [founds[f]];
          for (var x = 0; x < exs.length; x++) {
            map2[theme.name + '/' + exs[x]] = { theme: theme.name, inner: exs[x] };
            if (hint2 === null && pkgDemo && spBase(exs[x]) === 'demo.png') wantTop2 = true;
          }
        }
      }
      if (wantTop2) map2['__pkg__/demo.png'] = { theme: '__pkg__', inner: 'demo.png' };
      var arr = Object.keys(map2).map(function (k) { return map2[k]; });
      if (arr.length) return arr;
    }
    return [];
  }

  log.push('底包：' + baseName);
  log.push('识别主题：' + (pkg.themes.map(function (t) { return t.name; }).join('、') || '无（结构异常）'));
  if (pkg.topInfo) log.push('顶层 Info：' + pkg.topInfo);
  if (!pkg.themes.length) warnings.push('底包里没识别到主题目录（需要 主题/Info.txt + 主题/res/）');

  var entries = assets.filter(function (a) {
    var b = spBase(a.rel), bl = b.toLowerCase();
    if (b === '映射.txt' || b.charAt(0) === '.') return false;
    if (bl === 'thumbs.db' || bl === 'desktop.ini') return false;
    if (/\.(tmp|part|bak)$/.test(bl) || bl.slice(-1) === '~') return false;
    return true;
  }).sort(function (a, b) {
    var oa = a._order || 0, ob = b._order || 0;
    if (oa !== ob) return oa - ob;
    return a.rel < b.rel ? -1 : a.rel > b.rel ? 1 : 0;
  });
  if (!entries.length) warnings.push('素材目录里没有文件（可包含 映射.txt）');

  // 第一遍：显式给出的目标（不展开同名组）
  var explicit = {};
  var resolved = [];
  for (var ri = 0; ri < entries.length; ri++) {
    var tgs0 = resolveAsset(entries[ri].rel, false);
    resolved.push({ a: entries[ri], tgs: tgs0 });
    for (var e0 = 0; e0 < tgs0.length; e0++) explicit[keyOf(tgs0[e0])] = true;
  }

  var replacements = {};
  for (var r = 0; r < resolved.length; r++) {
    var asset = resolved[r].a, baseTgs = resolved[r].tgs;
    if (!baseTgs.length) {
      warnings.push('未匹配：' + asset.rel + '（底包找不到同名文件，可在 映射.txt 里指定目标）');
      continue;
    }
    matched++;
    var targetsMap = {};
    for (var b2 = 0; b2 < baseTgs.length; b2++) {
      var tg = baseTgs[b2], k1 = keyOf(tg);
      if (!targetsMap[k1]) targetsMap[k1] = tg;
      if (!sync || tg.theme === '__pkg__') continue;
      var th = themeByName(tg.theme);
      if (!th) continue;
      var group = expandSync(th, tg.inner);
      if (group.length <= 1) continue;
      var othersExplicit = false;
      for (var g = 0; g < group.length; g++) {
        if (group[g] !== tg.inner && explicit[th.name + '/' + group[g]]) { othersExplicit = true; break; }
      }
      if (othersExplicit) continue;
      for (var g2 = 0; g2 < group.length; g2++) {
        var kk = th.name + '/' + group[g2];
        if (!targetsMap[kk]) targetsMap[kk] = { theme: th.name, inner: group[g2] };
      }
    }
    var srcBytes = spB64ToBytes(asset.b64);
    var targetKeys = Object.keys(targetsMap);
    for (var t2 = 0; t2 < targetKeys.length; t2++) {
      var tg2 = targetsMap[targetKeys[t2]];
      var full;
      if (tg2.theme === '__pkg__') { full = pkg.topDemo; if (!full) continue; }
      else { var th2 = themeByName(tg2.theme); if (!th2) continue; full = th2.root + tg2.inner; }
      var prep = await spPrepareBytes(asset.rel, srcBytes, full, pkg, fit, warnings);
      replacements[full] = prep.bytes;
      actions.push(asset.rel + '  →  ' + full + (prep.note ? '（' + prep.note + '）' : ''));
    }
  }

  // 主题名写入顶层 Info.txt
  var name = (options.writeInfo === false) ? '' : (options.name || '').trim();
  if (name && pkg.topInfo) {
    var raw = await pkg.zip.files[pkg.topInfo].async('uint8array');
    var text;
    try { text = new TextDecoder('utf-8', { fatal: true }).decode(raw); }
    catch (e) { text = new TextDecoder('utf-8').decode(raw); }
    var nl = text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
    var lines = text.split(nl);
    var done = false;
    for (var l = 0; l < lines.length; l++) { if (lines[l].indexOf('Name=') === 0) { lines[l] = 'Name=' + name; done = true; break; } }
    if (!done) lines.unshift('Name=' + name);
    replacements[pkg.topInfo] = new TextEncoder().encode(lines.join(nl));
    actions.push('主题名 → ' + pkg.topInfo + ' Name=' + name);
  }

  log.push('素材文件 ' + entries.length + ' 个，命中 ' + matched + ' 个');
  log.push('将写入 ' + Object.keys(replacements).length + ' 个包内文件');
  for (var ai = 0; ai < actions.length; ai++) log.push('  ' + actions[ai]);
  for (var wi = 0; wi < warnings.length; wi++) log.push('[提示] ' + warnings[wi]);

  // 重新打包（保持原条目顺序、目录条目、原始修改时间，并修正 ZIP 头以完全兼容 iOS 百度输入法 .bdi）
  var zout = new JSZip();
  for (var ni = 0; ni < pkg.names.length; ni++) {
    var nname = pkg.names[ni], orig = pkg.entries[nname];
    var dt = (orig && orig.date) ? orig.date : new Date();
    if (orig.dir) {
      zout.file(nname, '', { dir: true, date: dt });
      continue;
    }
    var data;
    if (Object.prototype.hasOwnProperty.call(replacements, nname)) data = replacements[nname];
    else data = await orig.async('uint8array');
    zout.file(nname, data, { binary: true, date: dt, compression: 'DEFLATE', compressionOptions: { level: 6 } });
  }
  var outBytes = await zout.generateAsync({ type: 'uint8array', compression: 'DEFLATE', compressionOptions: { level: 6 } });
  outBytes = spFixZipHeaders(outBytes);
  log.push('');
  log.push('完成：写入 ' + Object.keys(replacements).length + ' 个文件，输出皮肤包 ' + outBytes.length + ' 字节');
  return { ok: true, b64: spBytesToB64(outBytes), log: log.join('\n'), replaced: Object.keys(replacements).length, matched: matched };
}

window.skinPatch = skinPatch;
