/* AnodE TV: the remote control of AnodE on the router. The TV itself can not run a VPN (webOS
 * gives apps none), so AnodE runs on the router and this app switches it, sets its mode and shows
 * what the subscription has used and has left. The calls go through the app's service
 * (com.anode.tv.service), which reaches the router's web API. ES5, for older TVs. */
(function () {
	'use strict';

	var SERVICE = 'luna://com.anode.tv.service/ctl';
	var KEY_BACK = 461;
	var $ = function (id) { return document.getElementById(id); };
	var status = {};
	var busy = false;

	// --- settings, kept on the TV -----------------------------------------------------------
	function load(name, fallback) {
		try { return localStorage.getItem('anode.' + name) || fallback; } catch (e) { return fallback; }
	}
	function save(name, value) {
		try { localStorage.setItem('anode.' + name, value); } catch (e) { /* not kept */ }
	}
	$('host').value = load('host', '192.168.1.1');
	$('user').value = load('user', 'root');
	$('pass').value = load('pass', '');

	function router() {
		return { host: $('host').value.trim(), user: $('user').value.trim() || 'root', pass: $('pass').value };
	}

	// --- the service ------------------------------------------------------------------------
	function ctl(args) {
		return new Promise(function (resolve, reject) {
			if (typeof PalmServiceBridge === 'undefined') {
				return reject(new Error('Runs on an LG TV only'));
			}
			var p = router();
			p.args = args;
			var bridge = new PalmServiceBridge();
			bridge.onservicecallback = function (text) {
				var r;
				try { r = JSON.parse(text); } catch (e) { return reject(new Error('Bad answer from the service')); }
				if (r.returnValue === false) return reject(new Error(r.errorText || 'The router did not answer'));
				resolve(r.stdout || '');
			};
			bridge.call(SERVICE, JSON.stringify(p));
		});
	}

	function json(text) {
		try { return JSON.parse(text); } catch (e) { return {}; }
	}

	function showError(err) {
		$('error').textContent = err ? String(err.message || err) : '';
	}

	// --- what the page shows ----------------------------------------------------------------
	function size(bytes) {
		bytes = +bytes || 0;
		if (bytes >= 1099511627776 * 100) return '∞';
		var units = ['B', 'KB', 'MB', 'GB', 'TB'], i = 0;
		while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
		return (i ? bytes.toFixed(bytes < 10 ? 2 : 1) : bytes) + ' ' + units[i];
	}

	function renderStatus(s) {
		status = s;
		var on = !!s.running;
		$('power').className = 'switch focusable' + (on ? ' on' : '');
		$('power').setAttribute('aria-label', on ? 'Disconnect' : 'Connect');
		$('state').textContent = !s.installed ? 'AnodE is not on the router' : on ? 'Connected' : 'Not Connected';
		$('engine').textContent = s.version ? 'Engine ' + s.version : '';
		$('pill').textContent = on ? 'Connected' : 'Not Connected';
		$('pill').className = 'pill ' + (on ? 'on' : 'off');
		var router = s.mode === 'router';
		$('modeValue').textContent = router ? 'Router' : 'Proxy';
		$('modeText').textContent = router
			? 'The whole home through the server, this TV too'
			: 'Only devices set to the proxy port 12334';
	}

	function renderUsage(sub) {
		var info = {};
		String(sub.userinfo || '').split(';').forEach(function (part) {
			var kv = part.trim().split('=');
			if (kv.length === 2) info[kv[0].trim().toLowerCase()] = +kv[1];
		});
		$('subTitle').textContent = sub.title || (status.source === 'link' ? 'Subscription' : 'No subscription link');
		if (!sub.userinfo) {
			['up', 'down', 'total', 'expire'].forEach(function (id) { $(id).textContent = '—'; });
			$('bar').style.width = '0';
			return;
		}
		var used = (info.upload || 0) + (info.download || 0);
		$('up').textContent = size(info.upload);
		$('down').textContent = size(info.download);
		$('total').textContent = info.total ? size(used) + ' / ' + size(info.total) : '∞';
		if (info.expire) {
			var d = new Date(info.expire * 1000);
			var days = Math.ceil((d - new Date()) / 86400000);
			$('expire').textContent = d.toLocaleDateString() + (days >= 0 ? ' (' + days + ' days)' : ' (expired)');
		} else {
			$('expire').textContent = '∞';
		}
		var pct = info.total ? Math.min(100, Math.round(used * 100 / info.total)) : 0;
		$('bar').style.width = pct + '%';
		$('bar').className = pct > 85 ? 'warn' : '';
	}

	function refresh(withUsage) {
		return ctl(['status']).then(function (text) {
			renderStatus(json(text));
			showError(null);
			if (withUsage) return ctl(['subinfo']).then(function (t) { renderUsage(json(t)); });
		}).catch(showError);
	}

	function act(args) {
		if (busy) return;
		busy = true;
		$('state').textContent = 'Working…';
		ctl(args).then(function () { return refresh(false); }, showError).then(function () { busy = false; });
	}

	// --- actions ----------------------------------------------------------------------------
	$('power').addEventListener('click', function () { act([status.running ? 'disable' : 'enable']); });
	$('mode').addEventListener('click', function () { act(['mode', status.mode === 'router' ? 'proxy' : 'router']); });
	$('restart').addEventListener('click', function () { act(['restart']); });
	$('save').addEventListener('click', function () {
		save('host', $('host').value.trim());
		save('user', $('user').value.trim());
		save('pass', $('pass').value);
		refresh(true);
	});

	// --- the remote: arrows move between the controls, OK presses, Back leaves ----------------
	function focusables() {
		return Array.prototype.slice.call(document.querySelectorAll('.focusable'));
	}
	function move(step) {
		var list = focusables();
		var i = list.indexOf(document.activeElement);
		var next = list[Math.max(0, Math.min(list.length - 1, i + step))] || list[0];
		next.focus();
	}
	document.addEventListener('keydown', function (e) {
		var el = document.activeElement;
		var typing = el && el.tagName === 'INPUT';
		switch (e.keyCode) {
			case 37: case 38: // left, up
				if (typing && e.keyCode === 37) return;
				move(-1); e.preventDefault(); break;
			case 39: case 40: // right, down
				if (typing && e.keyCode === 39) return;
				move(1); e.preventDefault(); break;
			case 13: // OK
				if (el && !typing && el.click) { el.click(); e.preventDefault(); }
				break;
			case KEY_BACK:
				if (typing) { el.blur(); $('save').focus(); } else if (window.PalmSystem && PalmSystem.platformBack) { PalmSystem.platformBack(); } else { window.close(); }
				e.preventDefault();
				break;
		}
	});

	$('power').focus();
	refresh(true);
	setInterval(function () { refresh(false); }, 5000);
	setInterval(function () { refresh(true); }, 300000);
})();
