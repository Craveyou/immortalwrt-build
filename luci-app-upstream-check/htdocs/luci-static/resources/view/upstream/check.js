'use strict';
'require view';
'require fs';
'require ui';
'require rpc';
'require dom';

var callCheck = rpc.declare({
	object: 'luci-app-upstream-check',
	method: 'check'
});

return view.extend({
	load: function() {
		return L.resolveDefault(callCheck(), {});
	},

	render: function(data) {
		var outdated = (data.status === 'outdated');

		var banner = E('div', { 'class': 'cbi-map' }, [
			E('h3', {}, _('上游版本状态')),
			E('div', { 'class': 'cbi-map-descr' }, [
				E('p', {}, [
					E('strong', {}, 'ImmortalWrt：'),
					' ' + _('当前版本') + ' ' + (data.current || '-') + '　',
					E('strong', {}, _('最新版本') + '：'),
					' ' + (data.latest || '-')
				]),
				E('p', {}, [
					E('strong', {}, 'Lucky：'),
					' ' + _('GitHub') + ' ' + (data.lucky_github || '-') + '　',
					E('strong', {}, _('官网') + '：'),
					' ' + (data.lucky_site || '-')
				])
			])
		]);

		var statusBox;

		if (data.error) {
			statusBox = E('div', { 'class': 'cbi-section-error' }, [
				E('p', {}, data.error)
			]);
		}
		else if (outdated) {
			statusBox = E('div', { 'class': 'cbi-section-error' }, [
				E('p', {}, [
					E('strong', {}, data.message),
					' ',
					_('请重新编译固件以获取更新：修改 build.yml 的 git clone tag 与 feeds.conf.default 的 commit 后重新触发 Actions。')
				])
			]);
		}
		else {
			statusBox = E('div', { 'class': 'cbi-section-info' }, [
				E('p', {}, [
					E('strong', {}, data.message || _('已是最新版本')),
					' ',
					_('若需自行检查，可运行仓库中的 check-upstream.sh。')
				])
			]);
		}

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('ImmortalWrt 上游更新检查')),
			statusBox,
			banner,
			E('p', {}, { 'class': 'cbi-value' },
				_('上次检查') + '：' + (data.checked || '-')),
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
