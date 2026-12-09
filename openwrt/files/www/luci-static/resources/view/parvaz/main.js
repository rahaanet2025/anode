'use strict';
'require view';
'require fs';
'require ui';
'require poll';

// Parvaz on the router: hiddify-core with one page to switch it on, give it a subscription and
// read what the subscription has left, in the order the Parvaz app shows them.

var CTL = '/usr/libexec/parvaz-ctl';

function ctl(args, json) {
	return json ? L.resolveDefault(fs.exec_direct(CTL, args, 'json'), {})
		: L.resolveDefault(fs.exec_direct(CTL, args), '');
}

function size(bytes) {
	bytes = +bytes || 0;
	if (bytes >= 1099511627776 * 100) return '∞';
	var units = ['B', 'KB', 'MB', 'GB', 'TB'], i = 0;
	while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
	return (i ? bytes.toFixed(bytes < 10 ? 2 : 1) : bytes) + ' ' + units[i];
}

function parseUserinfo(text) {
	var info = {};
	(text || '').split(';').forEach(function(part) {
		var kv = part.trim().split('=');
		if (kv.length == 2) info[kv[0].trim().toLowerCase()] = +kv[1];
	});
	return info;
}

function card(title, body) {
	return E('div', { 'class': 'cbi-section', 'style': 'border-radius:12px' }, [
		E('h3', {}, title),
		E('div', { 'class': 'cbi-section-node', 'style': 'padding:8px 12px' }, body)
	]);
}

function row(label, value) {
	return E('div', { 'class': 'cbi-value' }, [
		E('label', { 'class': 'cbi-value-title' }, label),
		E('div', { 'class': 'cbi-value-field' }, value)
	]);
}

return view.extend({
	load: function() {
		return Promise.all([ ctl(['status'], true), ctl(['subinfo'], true) ]).then(function(r) {
			var status = r[0] || {};
			if (!status.conffile) return [ status, r[1], '' ];
			return L.resolveDefault(fs.read(status.conffile), '').then(function(content) {
				return [ status, r[1], content ];
			});
		});
	},

	statusText: function(status) {
		if (!status.installed) return _('hiddify-core is not installed: run the Parvaz installer.');
		return status.running ? _('Connected') : _('Not Connected');
	},

	render: function(data) {
		var self = this, status = data[0] || {}, sub = data[1] || {}, content = (data[2] || '').trim();

		var stateText = E('strong', { 'style': 'font-size:1.2em' }, this.statusText(status));
		var power = E('button', {
			'class': 'btn cbi-button ' + (status.running ? 'cbi-button-reset' : 'cbi-button-apply'),
			'disabled': status.installed ? null : true,
			'click': ui.createHandlerFn(this, function() {
				return ctl([ status.running ? 'disable' : 'enable' ]).then(function() { location.reload(); });
			})
		}, status.running ? _('Disconnect') : _('Connect'));

		var mode = E('select', { 'class': 'cbi-input-select' }, [
			E('option', { 'value': 'router', 'selected': status.mode == 'router' ? '' : null }, _('Router: the whole network through the server')),
			E('option', { 'value': 'proxy', 'selected': status.mode != 'router' ? '' : null }, _('Proxy: only the proxy port (12334)'))
		]);
		mode.addEventListener('change', function() {
			ui.showModal(_('Applying'), [ E('p', { 'class': 'spinning' }, _('Restarting the engine')) ]);
			ctl([ 'mode', mode.value ]).then(function() { location.reload(); });
		});

		var restart = E('button', {
			'class': 'btn cbi-button',
			'click': ui.createHandlerFn(this, function() { return ctl([ 'restart' ]).then(function() { location.reload(); }); })
		}, _('Restart'));

		// The subscription: a link, or a whole config pasted in.
		var source = E('textarea', {
			'class': 'cbi-input-textarea', 'rows': content.indexOf('\n') > 0 ? 8 : 2,
			'style': 'width:100%;font-family:monospace',
			'placeholder': 'https://... (subscription link), vless://..., or a sing-box config'
		}, [ content ]);
		var save = E('button', {
			'class': 'btn cbi-button cbi-button-save',
			'click': ui.createHandlerFn(this, function() {
				var text = source.value.trim() + '\n';
				return fs.write(status.conffile || '/etc/hiddify-core/config.json', text)
					.then(function() { return ctl([ 'restart' ]); })
					.then(function() { location.reload(); })
					.catch(function(e) { ui.addNotification(null, E('p', e.message)); });
			})
		}, _('Save and restart'));

		// What the subscription has used and has left, as its server reports it.
		var info = parseUserinfo(sub.userinfo);
		var usage = [];
		if (sub.userinfo) {
			var used = (info.upload || 0) + (info.download || 0);
			var total = info.total || 0;
			var pct = total > 0 ? Math.min(100, Math.round(used * 100 / total)) : 0;
			var expire = info.expire ? new Date(info.expire * 1000) : null;
			var days = expire ? Math.ceil((expire - new Date()) / 86400000) : null;
			usage = [
				row(_('Used'), E('span', {}, '↑ ' + size(info.upload) + '   ↓ ' + size(info.download))),
				row(_('Total'), E('span', {}, total ? size(used) + ' / ' + size(total) : '∞')),
				row(_('Expires'), E('span', { 'style': days != null && days < 3 ? 'color:#ff453a' : '' },
					expire ? expire.toLocaleDateString() + ' (' + days + ' ' + _('days') + ')' : '∞')),
				total ? E('div', { 'style': 'height:6px;border-radius:3px;background:#3a3a3c;margin:8px 0' }, [
					E('div', { 'style': 'height:6px;border-radius:3px;width:' + pct + '%;background:' + (pct > 85 ? '#ff453a' : '#0a84ff') })
				]) : ''
			];
		} else if (status.source == 'link') {
			usage = [ E('em', {}, _('The subscription sends no usage numbers.')) ];
		} else {
			usage = [ E('em', {}, _('Usage shows for a subscription link.')) ];
		}

		var log = E('pre', { 'style': 'max-height:320px;overflow:auto;font-size:11px;white-space:pre-wrap' }, '');
		var refreshLog = function() {
			return ctl([ 'log', '150' ]).then(function(text) { log.textContent = text || _('No log yet.'); });
		};
		refreshLog();
		poll.add(function() {
			return ctl([ 'status' ], true).then(function(s) {
				stateText.textContent = self.statusText(s);
			});
		}, 5);

		return E('div', {}, [
			E('h2', {}, 'Parvaz'),
			E('div', { 'class': 'cbi-map-descr' },
				_('Runs hiddify-core for the router. Every protocol of the Parvaz app works here; the fastest server of the subscription is picked and kept up by itself.')),
			card(_('Connection'), [
				row(_('Status'), stateText),
				row('', E('div', {}, [ power, ' ', restart ])),
				row(_('Mode'), mode),
				row(_('Engine'), E('span', {}, status.version || '-'))
			]),
			card(sub.title ? _('Subscription') + ': ' + sub.title : _('Subscription'), usage.concat([
				E('div', { 'style': 'margin-top:12px' }, [ source ]),
				E('div', { 'style': 'margin-top:8px' }, [ save ])
			])),
			card(_('Log'), [ log, E('button', { 'class': 'btn cbi-button', 'click': refreshLog }, _('Refresh')) ])
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
