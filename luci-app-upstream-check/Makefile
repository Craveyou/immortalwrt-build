include $(TOPDIR)/rules.mk

LUCI_TITLE:=LuCI for ImmortalWrt upstream version check
LUCI_DEPENDS:=+luci-base +curl
LUCI_PKGARCH:=all

PKG_NAME:=luci-app-upstream-check
PKG_VERSION:=1.0.0
PKG_RELEASE:=1
PKG_PO_VERSION:=$(PKG_VERSION)

LUCI_MINIFY_JS:=0
LUCI_MINIFY_CSS:=0

include $(TOPDIR)/feeds/luci/luci.mk

define Package/$(PKG_NAME)/conffiles
/etc/config/upstream-check
endef

define Package/$(PKG_NAME)/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
/etc/init.d/rpcd reload >/dev/null 2>&1 || true
rm -rf /tmp/luci-indexcache
exit 0
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
