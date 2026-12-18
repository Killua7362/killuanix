// Preload for @zereight/mcp-gitlab's SOCKS path (createSocksConnect in
// build/gitlab-client-pool.js). undici hands its connector `port: ""` for
// default-port URLs and `servername: null`, which the server forwards
// verbatim to SocksProxyAgent.connect → SOCKS CONNECT to port 0
// ("ConnectionRefused") and TLS without SNI ("Host: localhost"). Normalise
// both. socks-proxy-agent is CJS but imported from ESM (no Module._load for
// it), so catch it when it require()s "socks" and patch once it's defined.
const Module = require("module");
const origLoad = Module._load;
let patched = false;
Module._load = function (request, parent) {
  const exp = origLoad.apply(this, arguments);
  if (!patched && request === "socks" && parent && /socks-proxy-agent/.test(parent.filename)) {
    patched = true;
    process.nextTick(() => {
      const Agent = parent.exports && parent.exports.SocksProxyAgent;
      if (!Agent) return;
      const orig = Agent.prototype.connect;
      Agent.prototype.connect = function (req, opts) {
        const o = { ...opts };
        if (!Number(o.port)) o.port = o.secureEndpoint ? 443 : 80;
        if (o.secureEndpoint && !o.servername) o.servername = o.host;
        return orig.call(this, req, o);
      };
    });
  }
  return exp;
};
