// AnodE TV's service: runs anode-ctl on the router, through the router's own web API (ubus over
// HTTP, as LuCI uses it). A service, not the page, makes the calls: a page may not reach another
// host on the LAN, a service may. ES5, for the Node.js of older TVs.
//
//   luna://com.anode.tv.service/ctl {host, user, pass, args: ["status"]}
//     -> {returnValue: true, stdout, stderr, code}

var Service = require('webos-service');
var http = require('http');

var service = new Service('com.anode.tv.service');
var sessions = {};
var NO_SESSION = '00000000000000000000000000000000';
var UBUS_PERMISSION_DENIED = 6;

function post(host, body, done) {
	var data = JSON.stringify(body);
	var parts = String(host).split(':');
	var req = http.request({
		host: parts[0],
		port: parts[1] ? +parts[1] : 80,
		path: '/ubus',
		method: 'POST',
		headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) }
	}, function (res) {
		var text = '';
		res.setEncoding('utf8');
		res.on('data', function (chunk) { text += chunk; });
		res.on('end', function () {
			var json;
			try { json = JSON.parse(text); } catch (e) {
				return done(new Error('The router answered ' + res.statusCode + ': is it OpenWrt with LuCI?'));
			}
			done(null, json);
		});
	});
	req.setTimeout(25000, function () { req.abort(); });
	req.on('error', function (e) { done(new Error('Can not reach the router at ' + host + ': ' + e.message)); });
	req.write(data);
	req.end();
}

// One ubus call; done(err, result, ubusStatus).
function call(host, sid, object, method, args, done) {
	post(host, { jsonrpc: '2.0', id: 1, method: 'call', params: [sid, object, method, args] }, function (err, r) {
		if (err) return done(err);
		if (r.error) return done(new Error(r.error.message || 'ubus error'), null, r.error.code);
		var result = r.result || [];
		if (result[0] !== 0) return done(new Error('ubus status ' + result[0]), null, result[0]);
		done(null, result[1] || {});
	});
}

function login(p, done) {
	call(p.host, NO_SESSION, 'session', 'login', { username: p.user || 'root', password: p.pass || '' }, function (err, r) {
		if (err) return done(new Error('The router refused the login: check the user and password'));
		sessions[p.host] = r.ubus_rpc_session;
		done(null, r.ubus_rpc_session);
	});
}

function ctl(p, done, retried) {
	function run(sid) {
		call(p.host, sid, 'file', 'exec', { command: '/usr/libexec/anode-ctl', params: p.args || ['status'] }, function (err, r, status) {
			if (err && status === UBUS_PERMISSION_DENIED && !retried) {
				// the session ran out: log in again, once
				delete sessions[p.host];
				return ctl(p, done, true);
			}
			if (err && status === UBUS_PERMISSION_DENIED) {
				return done(new Error('The router has no AnodE page: run the AnodE installer for OpenWrt'));
			}
			if (err) return done(err);
			done(null, r);
		});
	}
	if (sessions[p.host]) return run(sessions[p.host]);
	login(p, function (err, sid) {
		if (err) return done(err);
		run(sid);
	});
}

service.register('ctl', function (message) {
	var p = message.payload || {};
	if (!p.host) return message.respond({ returnValue: false, errorText: 'No router address' });
	ctl(p, function (err, r) {
		if (err) return message.respond({ returnValue: false, errorText: String(err.message || err) });
		message.respond({ returnValue: true, stdout: r.stdout || '', stderr: r.stderr || '', code: r.code || 0 });
	});
});
