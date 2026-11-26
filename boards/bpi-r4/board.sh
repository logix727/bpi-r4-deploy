# Banana Pi BPI-R4 (4 GB, 8 GB, PoE), sourced by build.sh.

# common/patches/wifi/ patches this board takes (standard variant only).
# Ivan Mironov's mt76 tx_power patch (for BE14 cards with a bad EEPROM) is
# enabled in this fork: this BE14 card has zero 2.4/5 GHz tx_power in efuse
# and is capped at 6-7 dBm without it.
WIFI_PATCHES="
	mac80211/0999-fix-mac80211-btwt-ap-mode-he-btwt-supported.patch
	hostapd/0264-wpa_s-add-btwt-join-command.patch
	mt76/100-wifi-mt76-mt7996-Use-tx_power-from-default-fw-if-EEP.patch
	mt76/9999-w-mt7996-per-band-leds.patch
	mt76/9999-w-mt76-share-tpt-led-trigger.patch
"

board_tree() {
	local b=$REPO/boards/bpi-r4

	add_common_tree_patches
	\cp "$b"/patches/uboot/*.patch package/boot/uboot-mediatek/patches/
	\cp "$b"/patches/target/*.patch target/linux/mediatek/patches-6.12/
	\cp "$b/filogic.mk" target/linux/mediatek/image/filogic.mk

	# Ethernet/board LEDs: leds overlay on top of the NVMe one, PHY LED trigger
	sed -i 's/mt7988a-bananapi-bpi-r4-nvme$/mt7988a-bananapi-bpi-r4-nvme mt7988a-bananapi-bpi-r4-leds/' target/linux/mediatek/image/filogic.mk
	echo "CONFIG_LED_TRIGGER_PHY=y" >> target/linux/mediatek/filogic/config-6.12

	\cp "$b/arm-trusted-firmware-mediatek-Makefile" package/boot/arm-trusted-firmware-mediatek/Makefile

	echo "CONFIG_BLK_DEV_NVME=y" >> target/linux/mediatek/filogic/config-6.12
	[ "$VARIANT" = wired ] && echo "CONFIG_TASK_IO_ACCOUNTING=y" >> target/linux/mediatek/filogic/config-6.12
	return 0
}

board_packages() {
	[ "$VARIANT" = standard ] || return 0
	\cp -r "$REPO/common/packages/luci-app-wifimgr" feeds/luci/applications/luci-app-wifimgr
}

board_after_feeds() {
	# Fork change: MediaTek's smp-mt76.sh (smp_util) creates an nft flowtable with
	# "flags offload" at boot, on every net hotplug and on every Wi-Fi setup.
	# Offloaded flows skip the qdisc, so SQM/cake shapes nothing. Drop the calls.
	local f found=0
	for f in $(find ../mtk-openwrt-feeds/feed/app/smp_util feeds package -path '*smp_util*' -name smp-mt76.sh 2>/dev/null); do
		sed -i -E 's/^([[:space:]]*)(nftables|iptables)_flowoffload_enable .*/\1: # flow offload disabled (bypasses SQM)/' "$f"
		if grep -qE '^[[:space:]]*(nftables|iptables)_flowoffload_enable ' "$f"; then
			echo "smp-mt76.sh: flow offload calls still present in $f" >&2
			return 1
		fi
		found=1
	done
	[ "$found" = 1 ] || { echo "smp-mt76.sh not found, cannot disable flow offload" >&2; return 1; }
	return 0
}

board_config() {
	# The OpenWrt SDK is per target, so it covers the Pro 8X too
	# (published as release-sdk).
	[ "$VARIANT" = standard ] && echo "CONFIG_SDK=y" >> .config
	return 0
}
