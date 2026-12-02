'use strict';
'require view';
'require fs';
'require ui';
'require rpc';
'require dom';

var callCheck = rpc.declare({
	object: 'upstream-check',
	method: 'check'
});

return view.extend({
	load: function() {
		return L.resolveDefault(callCheck(), {});
	},

	render: function(data) {
		// RPC 失败时 L.resolveDefault 会给出 {}；某些固件版本还会把结果包成 {result:{...}}
		if (data && data.result && typeof data.result === 'object')
			data = data.result;
		if (!data || typeof data !== 'object' || Object.keys(data).length === 0) {
			return E('div', { 'class': 'cbi-map' }, [
				E('h2', {}, _('ImmortalWrt 上游更新检查')),
				E('div', { 'class': 'cbi-section-error' }, [
					E('p', {}, _('查询失败：RPC 未返回数据。请确认 rpcd 已重启（/etc/init.d/rpcd restart）且 ACL 已生效。'))
				])
			]);
		}

		// 值一律转字符串，避免后端返回非字符串对象时渲染成 [object Object]
		function val(v) {
			if (v === null || v === undefined || v === '')
				return '-';
			if (typeof v === 'object')
				return JSON.stringify(v);
			return String(v);
		}
		var outdated = (data.status === 'outdated');

		var banner = E('div', { 'class': 'cbi-map' }, [
			E('h3', {}, _('上游版本状态')),
			E('div', { 'class': 'cbi-map-descr' }, [
				E('p', {}, [
					E('strong', {}, 'ImmortalWrt：'),
					' ' + _('当前版本') + ' ' + val(data.current) + '　',
					E('strong', {}, _('最新版本') + '：'),
					' ' + val(data.latest)
				]),
				E('p', {}, [
					E('strong', {}, 'Lucky：'),
					' ' + _('GitHub') + ' ' + val(data.lucky_github) + '　',
					E('strong', {}, _('官网') + '：'),
					' ' + val(data.lucky_site)
				])
			])
		]);

		var statusBox;

		if (data.error) {
			statusBox = E('div', { 'class': 'cbi-section-error' }, [
				E('p', {}, val(data.error))
			]);
		}
		else if (outdated) {
			statusBox = E('div', { 'class': 'cbi-section-error' }, [
				E('p', {}, [
					E('strong', {}, val(data.message)),
					' ',
					_('请重新编译固件以获取更新：修改 build.yml 的 git clone tag 与 feeds.conf.default 的 commit 后重新触发 Actions。')
				])
			]);
		}
		else {
			statusBox = E('div', { 'class': 'cbi-section-info' }, [
				E('p', {}, [
					E('strong', {}, val(data.message || _('已是最新版本'))),
					' ',
					_('若需自行检查，可运行仓库中的 check-upstream.sh。')
				])
			]);
		}

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('ImmortalWrt 上游更新检查')),
			statusBox,
			banner,
			E('p', { 'class': 'cbi-value' },
				_('上次检查') + '：' + val(data.checked)),
			E('div', { 'class': 'cbi-page-actions' }, [
				E('button', {
					'class': 'cbi-button cbi-button-action',
					'click': ui.createHandlerFn(self, function() {
						ui.addNotification(null, E('p', {}, _('正在查询…')), 'info');
						return L.resolveDefault(callCheck(), {}).then(function(res) {
							location.reload();
						});
					})
				}, _('立即检查'))
			])
		]);
	}
});
