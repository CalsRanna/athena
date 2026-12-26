/// 远程审批 Web 客户端（手机扫码后在浏览器中打开）。
///
/// 页面内嵌与 [RemoteCipher] 一致的 HMAC-CTR 加密实现（纯 JS SHA-256/HMAC），
/// 因此在非安全上下文（局域网 http）中也能工作。
const String remoteWebClientHtml = r'''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"/>
<meta name="theme-color" content="#0d1117"/>
<meta name="apple-mobile-web-app-capable" content="yes"/>
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent"/>
<meta name="apple-mobile-web-app-title" content="Athena"/>
<link rel="manifest" href="/manifest.webmanifest"/>
<link rel="icon" href="/icon.svg" type="image/svg+xml"/>
<link rel="apple-touch-icon" href="/icon.svg"/>
<title>Athena 远程审批</title>
<style>
body{margin:0;padding:calc(16px + env(safe-area-inset-top)) 16px calc(16px + env(safe-area-inset-bottom));font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"PingFang SC","Microsoft YaHei",sans-serif;background:#0d1117;color:#e6edf3;}
h1{font-size:1.3em;margin:0 0 8px;}
h2{font-size:1.05em;margin:18px 0 8px;}
#status{font-size:.85em;color:#8b949e;margin-bottom:12px;word-break:break-all;}
.card{background:#161b22;border:1px solid #30363d;border-radius:8px;padding:12px;margin-bottom:10px;}
.title{font-weight:600;margin-bottom:4px;}
.meta{font-size:.8em;color:#8b949e;margin-bottom:8px;}
.tool{border-top:1px solid #30363d;padding-top:8px;margin-top:8px;}
.toolname{font-size:.9em;margin-bottom:6px;}
button{font:inherit;font-size:.9em;padding:8px 12px;margin:4px 6px 0 0;border-radius:6px;border:1px solid #30363d;background:#21262d;color:#e6edf3;}
button.primary{background:#238636;border-color:#2ea043;color:#fff;}
button.danger{background:#30363d;}
.empty{color:#8b949e;font-size:.9em;padding:12px 0;}
</style>
</head>
<body>
<h1>Athena 远程审批</h1>
<div id="status">正在连接…</div>
<h2>等待处理</h2>
<div id="pending"><div class="empty">加载中…</div></div>
<h2>全部会话</h2>
<div id="sessions"><div class="empty">加载中…</div></div>
<script>
function utf8(str) { return new TextEncoder().encode(str); }
function concat() {
  var total = 0;
  for (var i = 0; i < arguments.length; i++) total += arguments[i].length;
  var out = new Uint8Array(total);
  var offset = 0;
  for (var j = 0; j < arguments.length; j++) {
    out.set(arguments[j], offset);
    offset += arguments[j].length;
  }
  return out;
}
function hexToBytes(hex) {
  var out = new Uint8Array(hex.length / 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.substr(i * 2, 2), 16);
  }
  return out;
}
function b64(bytes) {
  var s = '';
  for (var i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
  return btoa(s);
}
function unb64(str) {
  var bin = atob(str);
  var out = new Uint8Array(bin.length);
  for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
function rotr(x, n) { return (x >>> n) | (x << (32 - n)); }
var SHA_K = [
  0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
  0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
  0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
  0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
  0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
  0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
  0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
  0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
];
function sha256(data) {
  var H = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19];
  var msg = Array.from(data);
  var bitLen = data.length * 8;
  msg.push(0x80);
  while (msg.length % 64 !== 56) msg.push(0);
  msg.push(0, 0, 0, 0, (bitLen >>> 24) & 255, (bitLen >>> 16) & 255, (bitLen >>> 8) & 255, bitLen & 255);
  for (var off = 0; off < msg.length; off += 64) {
    var w = new Array(64).fill(0);
    for (var i = 0; i < 16; i++) {
      w[i] = (msg[off + i * 4] << 24) | (msg[off + i * 4 + 1] << 16) | (msg[off + i * 4 + 2] << 8) | msg[off + i * 4 + 3];
    }
    for (var k = 16; k < 64; k++) {
      var s0 = rotr(w[k - 15], 7) ^ rotr(w[k - 15], 18) ^ (w[k - 15] >>> 3);
      var s1 = rotr(w[k - 2], 17) ^ rotr(w[k - 2], 19) ^ (w[k - 2] >>> 10);
      w[k] = (w[k - 16] + s0 + w[k - 7] + s1) | 0;
    }
    var a = H[0], b = H[1], c = H[2], d = H[3], e = H[4], f = H[5], g = H[6], h = H[7];
    for (var r = 0; r < 64; r++) {
      var S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      var ch = (e & f) ^ (~e & g);
      var temp1 = (h + S1 + ch + SHA_K[r] + w[r]) | 0;
      var S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      var maj = (a & b) ^ (a & c) ^ (b & c);
      var temp2 = (S0 + maj) | 0;
      h = g; g = f; f = e; e = (d + temp1) | 0;
      d = c; c = b; b = a; a = (temp1 + temp2) | 0;
    }
    H[0] = (H[0] + a) | 0; H[1] = (H[1] + b) | 0; H[2] = (H[2] + c) | 0; H[3] = (H[3] + d) | 0;
    H[4] = (H[4] + e) | 0; H[5] = (H[5] + f) | 0; H[6] = (H[6] + g) | 0; H[7] = (H[7] + h) | 0;
  }
  var out = new Uint8Array(32);
  for (var n = 0; n < 8; n++) {
    out[n * 4] = (H[n] >>> 24) & 255;
    out[n * 4 + 1] = (H[n] >>> 16) & 255;
    out[n * 4 + 2] = (H[n] >>> 8) & 255;
    out[n * 4 + 3] = H[n] & 255;
  }
  return out;
}
function hmac(key, data) {
  var block = 64;
  var k = key.length > block ? sha256(key) : key;
  var kk = new Uint8Array(block);
  kk.set(k);
  var ipad = new Uint8Array(block);
  var opad = new Uint8Array(block);
  for (var i = 0; i < block; i++) {
    ipad[i] = kk[i] ^ 0x36;
    opad[i] = kk[i] ^ 0x5c;
  }
  return sha256(concat(opad, sha256(concat(ipad, data))));
}
function makeCipher(key) {
  function keystream(seq, len) {
    var out = new Uint8Array(len);
    var off = 0;
    var counter = 0;
    while (off < len) {
      var block = hmac(key, utf8('ks|' + seq + '|' + counter));
      var take = Math.min(block.length, len - off);
      out.set(block.subarray(0, take), off);
      off += take;
      counter++;
    }
    return out;
  }
  function tagFor(seq, cipherBytes) {
    return hmac(key, concat(utf8('tag|' + seq + '|'), cipherBytes));
  }
  return {
    encrypt: function(seq, text) {
      var data = utf8(text);
      var ks = keystream(seq, data.length);
      var c = new Uint8Array(data.length);
      for (var i = 0; i < data.length; i++) c[i] = data[i] ^ ks[i];
      return JSON.stringify({seq: seq, c: b64(c), t: b64(tagFor(seq, c))});
    },
    decrypt: function(envelope) {
      var obj = JSON.parse(envelope);
      var c = unb64(obj.c);
      var t = unb64(obj.t);
      var expected = tagFor(obj.seq, c);
      if (t.length !== expected.length) throw new Error('tag');
      var diff = 0;
      for (var i = 0; i < t.length; i++) diff |= t[i] ^ expected[i];
      if (diff !== 0) throw new Error('tag');
      var ks = keystream(obj.seq, c.length);
      var data = new Uint8Array(c.length);
      for (var j = 0; j < c.length; j++) data[j] = c[j] ^ ks[j];
      return {seq: obj.seq, text: new TextDecoder().decode(data)};
    }
  };
}
function randomHex(n) {
  var a = new Uint8Array(n);
  crypto.getRandomValues(a);
  var s = '';
  for (var i = 0; i < a.length; i++) s += a[i].toString(16).padStart(2, '0');
  return s;
}
function esc(text) {
  return String(text == null ? '' : text).replace(/[&<>"']/g, function(c) {
    return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c];
  });
}
var params = new URLSearchParams(location.search);
var pairId = params.get('pair') || '';
var relayChannel = params.get('channel') || '';
var hashMatch = location.hash.match(/key=([0-9a-fA-F]+)/);
var secretHex = hashMatch ? hashMatch[1] : '';
var statusEl = document.getElementById('status');
var pendingEl = document.getElementById('pending');
var sessionsEl = document.getElementById('sessions');
var ws = null;
var clientNonce = '';
var cipher = null;
var clientSeq = 0;
var serverSeq = 0;
var connected = false;
var nextRequestId = 1;
var pendingCalls = {};
var sessions = [];
var snapshots = {};
var refreshTimer = null;

function setStatus(text) { statusEl.textContent = text; }
function sendEncrypted(obj) {
  if (!connected && obj.type !== 'auth') return;
  ws.send(cipher.encrypt(clientSeq++, JSON.stringify(obj)));
}
function request(method, paramsObj) {
  return new Promise(function(resolve, reject) {
    var id = nextRequestId++;
    pendingCalls[id] = {resolve: resolve, reject: reject};
    sendEncrypted({type: 'request', id: id, method: method, params: paramsObj || {}});
  });
}
function scheduleRefresh() {
  if (refreshTimer) return;
  refreshTimer = setTimeout(function() { refreshTimer = null; refresh(); }, 150);
}
function connect() {
  if (!pairId || !secretHex) {
    setStatus('缺少配对信息，请重新扫描桌面端二维码。');
    return;
  }
  var proto = location.protocol === 'https:' ? 'wss://' : 'ws://';
  var wsUrl;
  if (relayChannel) {
    wsUrl = proto + location.host + '/relay?channel=' + encodeURIComponent(relayChannel) + '&role=client';
  } else {
    wsUrl = proto + location.host + '/remote?pair=' + encodeURIComponent(pairId);
  }
  ws = new WebSocket(wsUrl);
  ws.onopen = function() {
    clientNonce = randomHex(16);
    ws.send(JSON.stringify({type: 'hello', pairingId: pairId, clientNonce: clientNonce}));
    setStatus('正在握手…');
  };
  ws.onmessage = function(ev) {
    var raw = ev.data;
    if (!cipher) {
      var msg = JSON.parse(raw);
      if (msg.type === 'challenge') {
        var key = hmac(hexToBytes(secretHex), utf8('athena-remote-v1:' + clientNonce + ':' + msg.serverNonce));
        cipher = makeCipher(key);
        ws.send(cipher.encrypt(clientSeq++, JSON.stringify({type: 'auth'})));
      } else if (msg.type === 'error') {
        setStatus(msg.message || '配对失败');
      }
      return;
    }
    var dec;
    try { dec = cipher.decrypt(raw); } catch (e) { return; }
    if (dec.seq !== serverSeq) return;
    serverSeq++;
    var payload = JSON.parse(dec.text);
    handleMessage(payload);
  };
  ws.onclose = function() {
    connected = false;
    setStatus('连接已断开');
  };
  ws.onerror = function() { setStatus('连接出错'); };
}
function handleMessage(msg) {
  if (msg.type === 'ready') {
    connected = true;
    setStatus('已通过加密通道连接');
    refresh();
    return;
  }
  if (msg.type === 'response' || msg.type === 'error') {
    var call = pendingCalls[msg.id];
    if (!call) return;
    delete pendingCalls[msg.id];
    if (msg.type === 'response') call.resolve(msg.result);
    else call.reject(new Error(msg.message || '请求失败'));
    return;
  }
  if (msg.type === 'event') scheduleRefresh();
}
function refresh() {
  if (!connected) return;
  request('sessions.list', {}).then(function(list) {
    sessions = Array.isArray(list) ? list : [];
    var jobs = [];
    sessions.forEach(function(s) {
      if (s.permissionCount > 0 || s.status === 'awaiting_permission' || s.attention === 'permission') {
        jobs.push(request('sessions.open', {sessionId: s.id}).then(function(snap) {
          snapshots[s.id] = snap;
        }).catch(function() {}));
      }
    });
    return Promise.all(jobs);
  }).then(function() { render(); }).catch(function(e) { setStatus(e.message); });
}
function render() {
  var pendingHtml = '';
  var sessionsHtml = '';
  sessions.forEach(function(s) {
    var snap = snapshots[s.id];
    var approvals = '';
    if (snap && snap.entries) {
      snap.entries.forEach(function(entry) {
        if (entry.kind === 'tool' && entry.permission) {
          var p = entry.permission;
          approvals += '<div class="tool"><div class="toolname">' + esc(entry.title || '需要授权') + '</div>';
          if (p.reason) approvals += '<div class="meta">' + esc(p.reason) + '</div>';
          (p.options || []).forEach(function(option) {
            var cls = option.kind === 'allowOnce' || option.kind === 'allowAlways' || option.kind === 'allowSession' ? 'primary' : 'danger';
            approvals += '<button class="' + cls + '" data-respond="' + esc(s.id) + '" data-request="' + esc(p.id) + '" data-option="' + esc(option.id) + '">' + esc(option.label) + '</button>';
          });
          approvals += '</div>';
        }
      });
    }
    if (approvals) {
      pendingHtml += '<div class="card"><div class="title">' + esc(s.title || '新会话') + '</div>' +
        '<div class="meta">' + esc(s.agentId) + ' · ' + esc(s.id) + '</div>' + approvals + '</div>';
    }
    sessionsHtml += '<div class="card"><div class="title">' + esc(s.title || '新会话') + '</div>' +
      '<div class="meta">' + esc(s.agentId) + ' · ' + esc(s.status) + (s.permissionCount ? ' · 待授权 ' + s.permissionCount : '') + '</div></div>';
  });
  pendingEl.innerHTML = pendingHtml || '<div class="empty">当前没有等待审批的操作</div>';
  sessionsEl.innerHTML = sessionsHtml || '<div class="empty">还没有会话</div>';
}
document.addEventListener('click', function(ev) {
  var target = ev.target;
  if (!target || !target.getAttribute) return;
  var respond = target.getAttribute('data-respond');
  if (!respond) return;
  var requestId = target.getAttribute('data-request');
  var optionId = target.getAttribute('data-option');
  target.disabled = true;
  request('permissions.respond', {sessionId: respond, requestId: requestId, optionId: optionId})
    .then(function() { return refresh(); })
    .catch(function(e) { setStatus('提交失败：' + e.message); target.disabled = false; });
});
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('/sw.js').catch(function() {});
}
connect();
</script>
</body>
</html>''';
