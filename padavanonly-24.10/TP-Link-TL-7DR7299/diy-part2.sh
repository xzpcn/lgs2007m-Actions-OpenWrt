#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After ./scripts/feeds update -a, Before ./scripts/feeds install -a)
#

rm -rf feeds/packages/net/open-app-filter
git clone https://github.com/destan19/OpenAppFilter package/OpenAppFilter
##-----Update golang for luci-app-openlist2------
rm -rf feeds/packages/lang/golang
git clone https://github.com/sbwml/packages_lang_golang -b 26.x feeds/packages/lang/golang
git clone https://github.com/sbwml/luci-app-openlist2 package/openlist
git clone https://github.com/EasyTier/luci-app-easytier package/luci-app-easytier
git clone https://github.com/gdy666/luci-app-lucky package/lucky
##-----Fix nginx.config for luci-app-quickfile------
cat > feeds/packages/net/nginx-util/files/nginx.config << 'EOF'

config main global
	option uci_enable 'true'

config server '_lan'
	option server_name '_lan'
	list listen '80 default_server'
	list listen '[::]:80 default_server'
	list include 'conf.d/*.locations'
	option access_log 'off; # logd openwrt'
EOF
git clone https://github.com/sbwml/luci-app-quickfile package/quickfile
git clone --depth=1 https://github.com/LazuliKao/luci-theme-fluent /tmp/luci-theme-fluent
cp -a /tmp/luci-theme-fluent/package/* package/
git clone https://github.com/eamonxg/luci-theme-shadcn package/luci-theme-shadcn
rm -rf feeds/luci/themes/luci-theme-argon
git clone https://github.com/jerrykuku/luci-theme-argon package/luci-theme-argon
##-----------------Add OpenClash meta core------------------
curl -sL -m 30 --retry 2 https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-arm64.tar.gz -o /tmp/clash.tar.gz
tar zxvf /tmp/clash.tar.gz -C /tmp >/dev/null 2>&1
chmod +x /tmp/clash >/dev/null 2>&1
mkdir -p feeds/luci/applications/luci-app-openclash/root/etc/openclash/core
mv /tmp/clash feeds/luci/applications/luci-app-openclash/root/etc/openclash/core/clash_meta >/dev/null 2>&1
rm -rf /tmp/clash.tar.gz >/dev/null 2>&1
##-----------------Delete DDNS's examples-----------------
sed -i '/myddns_ipv4/,$d' feeds/packages/net/ddns-scripts/files/etc/config/ddns
##-----------------Display fixed frequency info for MT7988A-----------------
sed -i '/"mediatek"\/\*|"mvebu"\/\*)/i "mediatek/filogic_a73")\n\tcpu_freq="1.8GHz" ;;' package/emortal/autocore/files/generic/cpuinfo
##-----------------Remove password------------------
sed -i 's/^root:.*$/root:::0:99999:7:::/' package/base-files/files/etc/shadow

##-----------------Fix 10G Ethernet LED configuration------------------
sed -i '
  /led@3/,/};/ {
    s/function = LED_FUNCTION_LAN;/function = LED_FUNCTION_WAN;/
  }
' target/linux/mediatek/dts/mt7988a-tplink-tl-7dr7299-v1.dts
##-----------------Set status LED default-on------------------
sed -i '
  /tplink,tl-7dr7299-v1)/,/;;/ {
    /ucidef_set_led_netdev "wan" "WAN" "green:status" "wan" "link tx rx"/d
    /ucidef_set_led_netdev "10g-eth" "10G Ethernet" "mdio-bus:01:green:10ge" "eth1"/a\
\tucidef_set_led_default "status" "STATUS" "green:status" "1"\
\t_ucidef_set_led_trigger "status" "STATUS" "green:status" "default-on"
  }
' target/linux/mediatek/filogic_a73/base-files/etc/board.d/01_leds
##-----------------Add honk (kenzok8 24.10 Linux 6.6 experimental channel)-----------------
# nft-core 硬写的 CONFIG_NFT_QUEUE=n 会压制 kmod-nft-queue，去掉后由 honk 的依赖打开 nft_queue
sed -i '/CONFIG_NFT_QUEUE=n/d' package/kernel/linux/modules/netfilter.mk
[ -d "$GITHUB_WORKSPACE/padavanonly-24.10/honk" ] || { echo "honk package missing" >&2; exit 1; }
rm -rf package/honk package/luci-app-honk
cp -r "$GITHUB_WORKSPACE/padavanonly-24.10/honk" package/honk
cp -r "$GITHUB_WORKSPACE/padavanonly-24.10/luci-app-honk" package/luci-app-honk
##-----------------Add iStore + luci-app-route-tool-----------------
for p in istore/luci-app-store istore/luci-lib-taskd istore/luci-lib-xterm istore/taskd luci-app-route-tool; do
	name="${p#istore/}"
	[ -d "$GITHUB_WORKSPACE/padavanonly-24.10/$p" ] || { echo "package missing: $p" >&2; exit 1; }
	rm -rf "package/$name"
	cp -r "$GITHUB_WORKSPACE/padavanonly-24.10/$p" "package/$name"
done
# Windows 推送会丢可执行位，luci.mk 用 cp -p 安装 root/，这里补回来
chmod +x package/luci-app-store/root/bin/is-opkg \
	package/luci-app-store/root/etc/init.d/istore \
	package/luci-app-store/root/etc/uci-defaults/luci-app-store \
	package/luci-app-store/root/usr/libexec/istore/* \
	package/luci-app-store/root/usr/libexec/istore/ipv4-bin/* \
	package/luci-app-store/root/usr/libexec/istore/mirror-bin/* \
	package/luci-app-store/src/root-opkg/usr/libexec/istore/ipkg-build \
	package/luci-app-store/src/root-opkg/usr/share/opkg/intercept/rm \
	package/luci-app-route-tool/files/usr/libexec/route-tool \
	package/luci-app-route-tool/files/usr/libexec/route-tool.d/*.sh
##-----------------Force package selections into .config-----------------
if [ -n "$CONFIG_FILE" ]; then
	CFG="$GITHUB_WORKSPACE/$CONFIG_FILE"
	[ -f "$CFG" ] || { echo "CONFIG_FILE missing: $CFG" >&2; exit 1; }
	for opt in \
		CONFIG_PACKAGE_honk=y \
		CONFIG_PACKAGE_luci-app-honk=y \
		CONFIG_PACKAGE_kmod-nft-queue=y \
		CONFIG_PACKAGE_kmod-nfnetlink-queue=y \
		CONFIG_KERNEL_DEBUG_INFO=y \
		CONFIG_KERNEL_DEBUG_INFO_BTF=y \
		CONFIG_KERNEL_CGROUP_BPF=y \
		CONFIG_PACKAGE_luci-app-store=y \
		CONFIG_PACKAGE_luci-lib-taskd=y \
		CONFIG_PACKAGE_luci-lib-xterm=y \
		CONFIG_PACKAGE_taskd=y \
		CONFIG_PACKAGE_luci-app-route-tool=y \
		CONFIG_PACKAGE_luci-compat=y; do
		grep -qxF "$opt" "$CFG" || echo "$opt" >> "$CFG"
	done
fi
