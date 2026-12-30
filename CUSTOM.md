# alvinxhc/immortalwrt · custom-25.12 自定义编译

Fork 自 `immortalwrt/immortalwrt`，分支 `custom-25.12` 直接基于 tag **v25.12.3**（`r38521-8ad73ba681ca`，kernel 6.12.122）。

**上游文件一个没改**，只新增了下面这些文件，所以以后更新到新 release 只需要把这一笔提交 rebase 到新 tag 上（不会冲突）。

## 新增文件

| 文件 | 作用 |
|---|---|
| `config.seed` | x86_64 Generic 的镜像参数 + 包清单（**唯一需要手改的配置**） |
| `files/` | 原样注入镜像根目录（现在是 `etc/uci-defaults/99-lan-ip`：LAN 192.168.0.100、DHCP .150–.249、Asia/Shanghai） |
| `.github/scripts/configure.sh` | `config.seed` → `.config`：defconfig、自动补 `luci-i18n-*-zh-cn`、逐条校验漏包 |
| `.github/scripts/build.sh` | `make -jN`，失败后解析失败包串行重编（最多 3 轮） |
| `.github/workflows/build.yml` | 手动触发的 Actions 工作流（`workflow_dispatch`，push 不触发） |

## 当前配置要点

- 目标：`x86/64` Generic，squashfs-combined-efi + gzip + VDI，`ROOTFS_PARTSIZE=512`、`KERNEL_PARTSIZE=32`
- 官方 feeds：`feeds.conf.default` 里 tag 自带的 commit pin（packages / luci / routing / telephony / video）
- 私有 feeds（工作流里追加）：`nikki`、`momo`（nikkinikki-org，两套透明代理前端 + mihomo-meta）
- 透明代理三套：nikki / momo / homeproxy（运行时只能启用一个，抢同一 tproxy 和 53）；openclash 已移除
- DNS：dnsmasq-full、adguardhome、smartdns
- 其它：qbittorrent、docker、samba4、minidlna、filebrowser、wireguard、sqm、banip、ddns-go、frpc、netdata、ttyd、watchcat、nlbwmon 等（见 `config.seed`）；aria2/ariang 已移除
- **不含**：tsubasa 相关插件（暂缓）；`qbittorrent`（在 `config.seed` 里注释掉了：上次源码编译时 pin 的 packages 里 qt6tools 配置失败，需要时取消注释再试）

## 触发编译

- 网页：Actions → `build-immortalwrt-x86_64` → Run workflow → 分支选 `custom-25.12`
- 命令行：`gh workflow run build.yml -R alvinxhc/immortalwrt --ref custom-25.12`

产物（artifact 名 `immortalwrt-25.12.3-x86_64-custom`）：
`immortalwrt-25.12.3-x86-64-generic-squashfs-combined-efi.img.gz`、`.vdi`、`.manifest`、`sha256sums`、`config.buildinfo`、`feeds.buildinfo`、`config.full`。
失败时会另有 `build-log` artifact。

## 更新到新上游 release

```sh
git fetch --depth 1 https://github.com/immortalwrt/immortalwrt.git tag v25.12.x
git rebase --onto v25.12.x v25.12.3
git push --force-with-lease origin custom-25.12
```

（浅克隆下 `git rebase --onto` 需要新 tag 的提交已 fetch 进来；若 rebase 不行就用 `git checkout -B custom-25.12 v25.12.x` 再 cherry-pick 自定义提交。）
