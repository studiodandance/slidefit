// SlideFit — https://github.com/studiodandance/slidefit
// Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
// License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
// sf_convert_mac.js — 맥 변환기. OBS 스크립트가 /usr/bin/osascript -l JavaScript 로 따로 띄운다(OBS 를 막지 않음).
// 사용: osascript -l JavaScript sf_convert_mac.js <작업 파일(JSON, UTF-8)>
// 사진 읽기·EXIF 회전 = ImageIO(CGImageSource, 썸네일 변환 적용), 자르기·크기 조절 = CoreGraphics(보간 high), 저장 = CGImageDestination.
// 작업 파일·결과 줄 형식은 윈도우 변환기(sf_convert_win.ps1)와 같다 — sf_job.lua 머리 주석 참고.
ObjC.import('Foundation');
ObjC.import('CoreGraphics');
ObjC.import('ImageIO');

var EXTS = ['jpg', 'jpeg', 'png', 'bmp', 'gif', 'tif', 'tiff', 'webp', 'heic', 'heif'];
var STAMP_NAME = '.slidefit';
var PART_SUFFIX = '.part';
var FM = $.NSFileManager.defaultManager;

function readText(p) {
  var s = $.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null);
  return s.isNil() ? null : s.js;
}
function writeText(p, text) {
  return $(text).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null);
}
function appendLine(p, line) {
  var data = $(line + '\n').dataUsingEncoding($.NSUTF8StringEncoding);
  var h = $.NSFileHandle.fileHandleForWritingAtPath(p);
  if (h.isNil()) { data.writeToFileAtomically(p, false); return; }
  h.seekToEndOfFile; h.writeData(data); h.closeFile;
}
function isDir(p) {
  var d = Ref();
  return FM.fileExistsAtPathIsDirectory(p, d) && d[0];
}
function exists(p) { return FM.fileExistsAtPath(p); }
function mtime(p) {
  var a = FM.attributesOfItemAtPathError(p, null);
  return a.isNil() ? 0 : a.objectForKey('NSFileModificationDate').timeIntervalSince1970;
}
function remove(p) { if (exists(p)) FM.removeItemAtPathError(p, null); }
function join(a, b) { return a.replace(/\/+$/, '') + '/' + b; }
function extOf(name) { var i = name.lastIndexOf('.'); return i < 0 ? '' : name.slice(i + 1).toLowerCase(); }
function stemOf(name) { var i = name.lastIndexOf('.'); return i < 0 ? name : name.slice(0, i); }
function sortKey(rel) { return rel.toLowerCase().replace(/\d+/g, function (d) { return ('00000000000000000000' + d).slice(-20); }); }
function oneLine(s) { return String(s).replace(/[\t\r\n]+/g, ' '); }

// 사진 목록: 숨김·결과 폴더(.slidefit 있는 폴더)·out 폴더는 건너뛴다. 반환 = [{abs, rel}] (자연 정렬)
function listImages(src, recursive, out) {
  var found = [];
  function walk(dir, relDir) {
    var names = FM.contentsOfDirectoryAtPathError(dir, null);
    if (names.isNil()) return;
    names = names.js.map(function (n) { return n.js; });
    names.forEach(function (n) {
      if (n.charAt(0) === '.') return;
      var abs = join(dir, n), rel = relDir ? relDir + '/' + n : n;
      if (isDir(abs)) {
        if (recursive && abs !== out && !exists(join(abs, STAMP_NAME))) walk(abs, rel);
      } else if (EXTS.indexOf(extOf(n)) >= 0) {
        found.push({ abs: abs, rel: rel });
      }
    });
  }
  walk(src, '');
  found.sort(function (a, b) { var x = sortKey(a.rel), y = sortKey(b.rel); return x < y ? -1 : x > y ? 1 : 0; });
  return found;
}

// 결과 경로: out/<하위 폴더>/<앞 글자><이름>.<형식>. 이름이 겹치면(a.jpg·a.png) 뒤엣것에 _<원래 확장자>
function plan(items, job) {
  var used = {};
  return items.map(function (it) {
    var slash = it.rel.lastIndexOf('/');
    var sub = slash < 0 ? '' : it.rel.slice(0, slash);
    var base = it.rel.slice(slash + 1);
    var name = job.prefix + stemOf(base);
    var key = (sub + '/' + name).toLowerCase();
    if (used[key]) name = name + '_' + extOf(base);
    used[(sub + '/' + name).toLowerCase()] = true;
    var dir = sub ? join(job.out, sub) : job.out;
    return { src: it.abs, dir: dir, dst: join(dir, name + '.' + job.format) };
  });
}

// EXIF 방향을 적용한 원래 크기 사진 → { img: CGImage, tagged: 색 프로필이 들어 있나 } | null
function loadOriented(path) {
  var url = $.NSURL.fileURLWithPath(path);
  var source = $.CGImageSourceCreateWithURL(url, null);
  if (!source || source.isNil && source.isNil()) return null;
  var props = ObjC.castRefToObject($.CGImageSourceCopyPropertiesAtIndex(source, 0, null));
  if (!props || props.isNil()) return null;
  var w = props.objectForKey('PixelWidth'), h = props.objectForKey('PixelHeight');
  if (!w || w.isNil() || !h || h.isNil()) return null;
  var maxSide = Math.max(w.js, h.js);
  var opts = $.NSDictionary.dictionaryWithObjectsForKeys(
    $([true, true, maxSide]),
    $(['kCGImageSourceCreateThumbnailFromImageAlways', 'kCGImageSourceCreateThumbnailWithTransform', 'kCGImageSourceThumbnailMaxPixelSize']));
  var img = $.CGImageSourceCreateThumbnailAtIndex(source, 0, opts);
  if (!img) return null;
  var profile = props.objectForKey('ProfileName');
  return { img: img, tagged: !!profile && !profile.isNil() };
}

// 결과 크기·그릴 자리 계산(자르기 = 꽉 채우고 넘치는 곳 자름, 여백 = 다 보이게 줄임). 작은 사진 안 키우면 결과도 같은 비율로 작아진다
function layout(iw, ih, job) {
  var W = job.width, H = job.height;
  var s = job.mode === 'fit' ? Math.min(W / iw, H / ih) : Math.max(W / iw, H / ih);
  var k = 1;
  if (!job.upscale && s > 1) { k = 1 / s; s = 1; }
  var ow = Math.max(1, Math.round(W * k)), oh = Math.max(1, Math.round(H * k));
  var dw = iw * s, dh = ih * s;
  return { ow: ow, oh: oh, x: (ow - dw) / 2, y: (oh - dh) / 2, dw: dw, dh: dh };
}

function convertOne(src, dst, job) {
  var loaded = loadOriented(src);
  if (!loaded) return 'cannot read image';
  var img = loaded.img;
  var iw = $.CGImageGetWidth(img), ih = $.CGImageGetHeight(img);
  if (!iw || !ih) return 'cannot read image';
  var L = layout(iw, ih, job);
  // 색: OBS 는 사진을 sRGB 로 본다. 프로필이 든 사진(아이폰 Display P3·Adobe RGB)은 sRGB 로 바꾸고,
  // 프로필 없는 사진은 값 그대로 둔다(sRGB 로 '바꾸면' 오히려 ~8% 틀어짐 — 측정). RGB 가 아니면(흑백·CMYK) sRGB 로
  var cs = $.CGImageGetColorSpace(img);
  if (loaded.tagged || !cs || $.CGColorSpaceGetModel(cs) !== $.kCGColorSpaceModelRGB) cs = $.CGColorSpaceCreateWithName($.kCGColorSpaceSRGB);
  var ctx = $.CGBitmapContextCreate(null, L.ow, L.oh, 8, 0, cs, $.kCGImageAlphaPremultipliedLast);
  if (!ctx) return 'not enough memory';
  $.CGContextSetInterpolationQuality(ctx, $.kCGInterpolationHigh);
  if (job.format === 'jpg' || job.background !== 'transparent') {
    $.CGContextSetRGBFillColor(ctx, 0, 0, 0, 1);
    $.CGContextFillRect(ctx, $.CGRectMake(0, 0, L.ow, L.oh));
  }
  $.CGContextDrawImage(ctx, $.CGRectMake(L.x, L.y, L.dw, L.dh), img);
  var out = $.CGBitmapContextCreateImage(ctx);
  var part = dst + PART_SUFFIX;
  remove(part);
  var type = job.format === 'jpg' ? 'public.jpeg' : 'public.png';
  var dest = $.CGImageDestinationCreateWithURL($.NSURL.fileURLWithPath(part), $(type), 1, null);
  if (!dest) return 'cannot write file';
  var props = job.format === 'jpg'
    ? $.NSDictionary.dictionaryWithObjectForKey($(job.quality / 100), $('kCGImageDestinationLossyCompressionQuality')) : null;
  $.CGImageDestinationAddImage(dest, out, props);
  if (!$.CGImageDestinationFinalize(dest)) { remove(part); return 'cannot write file'; }
  remove(dst);
  if (!FM.moveItemAtPathToPathError(part, dst, null)) { remove(part); return 'cannot write file'; }
  return null;
}

// 사진 1장은 따로 띄운 osascript 가 변환한다 — JXA 는 CoreGraphics 메모리를 JS 쓰레기 수거 때까지 쥐고 있어
// 한 프로세스로 돌리면 큰 사진 1장에 ~160MB 씩 쌓인다(30장 4.9GB 측정). 자식이 끝나면 다 돌아온다. 반환 = 실패 사유 | null
function convertInChild(job, t) {
  var task = $.NSTask.alloc.init;
  var pipe = $.NSPipe.pipe;
  task.launchPath = '/usr/bin/osascript';
  task.arguments = $(['-l', 'JavaScript', job.self, 'one', job.jobFile, t.src, t.dst]);
  task.standardOutput = pipe;
  task.standardError = $.NSFileHandle.fileHandleWithNullDevice;
  task.launch;
  var data = pipe.fileHandleForReading.readDataToEndOfFile;
  task.waitUntilExit;
  var said = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js.trim();
  if (task.terminationStatus !== 0) return 'converter stopped (' + task.terminationStatus + ')';
  return said === 'ok' ? null : (said || 'unknown error');
}

function runOne(jobFile, src, dst) {
  var job = JSON.parse(readText(jobFile) || 'null');
  if (!job) return 'bad job file';
  var why;
  try { why = convertOne(src, dst, job); } catch (e) { why = 'error: ' + e; }
  return why || 'ok';
}

// 정해 준 사진만 변환(job.tasks). 결과 이름에 설정·원본이 들어 있어 결과가 있고 원본보다 새것이면 건너뛴다
function runTasks(job) {
  appendLine(job.result, 'TOTAL\t' + job.tasks.length);
  job.tasks.forEach(function (t) {
    if (exists(t.dst) && mtime(t.dst) >= mtime(t.src)) { appendLine(job.result, 'SKIP\t' + t.src + '\t' + t.dst); return; }
    var dir = t.dst.slice(0, t.dst.lastIndexOf('/')), marker = join(dir, STAMP_NAME);
    FM.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(dir, true, $(), $());
    if (!exists(marker)) writeText(marker, 'slides');   // 결과 폴더 표시(폴더 변환이 사진으로 다시 읽지 않게)
    var why = convertInChild(job, t);
    appendLine(job.result, why ? 'FAIL\t' + t.src + '\t' + oneLine(why) : 'OK\t' + t.src + '\t' + t.dst);
  });
  appendLine(job.result, 'END');
}

function run(argv) {
  if (argv[0] === 'one') return runOne(argv[1], argv[2], argv[3]);
  var job = JSON.parse(readText(argv[0]) || 'null');
  if (!job) return 'bad job file';
  job.jobFile = argv[0];
  writeText(job.result, '');
  if (job.tasks) { runTasks(job); return; }
  if (!isDir(job.src)) { appendLine(job.result, 'ERROR\tsource folder not found'); appendLine(job.result, 'END'); return; }
  FM.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(job.out, true, $(), $());
  var stampPath = join(job.out, STAMP_NAME);
  var sameSettings = readText(stampPath) === job.stamp;
  if (!sameSettings) remove(stampPath);   // 설정이 바뀌었으면 끝까지 마친 뒤에만 다시 적는다(중간 취소 대비)
  var tasks = plan(listImages(job.src, job.recursive, job.out), job);
  appendLine(job.result, 'TOTAL\t' + tasks.length);
  tasks.forEach(function (t) {
    if (sameSettings && exists(t.dst) && mtime(t.dst) >= mtime(t.src)) { appendLine(job.result, 'SKIP\t' + t.src + '\t' + t.dst); return; }
    FM.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(t.dir, true, $(), $());
    var why = convertInChild(job, t);
    appendLine(job.result, why ? 'FAIL\t' + t.src + '\t' + oneLine(why) : 'OK\t' + t.src + '\t' + t.dst);
  });
  writeText(stampPath, job.stamp);
  appendLine(job.result, 'END');
}
