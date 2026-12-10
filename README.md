<div align="center">
  <img src="https://count.getloli.com/@azurlanejmbq?name=azurlanejmbq&theme=moebooru&padding=7&offset=0&align=top&scale=1&pixelated=1&darkmode=auto" alt="访问计数" />
  <h3 align="center">Azurlane Build</h3>

  ![forks](https://img.shields.io/github/forks/Chtholly344/Azurlane-Build.svg?style=flat&label=分支数)
  ![stars](https://img.shields.io/github/stars/Chtholly344/Azurlane-Build?style=flat&label=星标数)
  ![issues](https://img.shields.io/github/issues/Chtholly344/Azurlane-Build)
  <p align="center">
    使用Github Workflow自动构建对应区服的APK/XAPK
    <br />
    <br />
    <a>发现问题？提交</a>
    <a href="https://github.com/Chtholly344/Azurlane-Build/issues">Issue</a>
  </p>

</div>

---

## ⚠️ 重要提示

**维护说明**：这个仓库现在主要靠 AI 辅助维护，各渠道服的自动取链会陆续补，更新以 AI 为主、人工把关。有动手能力的朋友可以直接 fork 自己改，不用等上游。

本项目仅用于学习和研究，请在遵守相关法律法规的前提下使用本项目，若您违规使用使用本项目，那么所导致的一切后果将由您本人承担。

- **风险警告**：使用mod可能涉及未知风险，如果您坚持使用，那么您将承担可能会造成的任何后果，包括但不限于您的游戏账号被封禁
- **登录问题**：重新打包的APK签名与官方版本不同，可能导致第三方授权登录失败。请优先使用二维码或验证码登录。或使用此[方案](https://github.com/JMBQ/azurlane/issues/155#issue-3786864655)解决

---

## 🚀 如何构建

### 怎么跑

进入 **Actions → APK AzurLane JMBQ Build Work → Run workflow**，只有两个输入框要管：

| 输入 | 说明 |
| --- | --- |
| `server_name` | 区服名，**必填**。全部不分大小写 |
| `download_url` | APK 直链，**可留空**。留空时自动从对应商店或官网取当前最新直链 |

`server_name` 能填的渠道：

| 填写 | 渠道 | 直链来源 |
| --- | --- | --- |
| `bilibili`（或任意未识别的写法） | 官服 B 服 | 碧蓝官网下载接口 |
| `Xiaomi` | 小米 | 小米应用商店 |
| `vivo` | vivo | vivo 应用商店搜索接口 |
| `4399` | 4399 | a.4399.cn 移动详情页 |
| `360` / `Qihoo` | 360 | m.app.so.com 详情页 |
| `lenovo` / `联想` | 联想 | 乐商店搜索 + yydownload |
| `yyb` / `Tencent` | 应用宝 | sj.qq.com 详情页 |
| `jiuyou` / `uc` | 九游（UC） | a.9game.cn 页面 |
| `huawei` | 华为（大小写都行） | apkeep 华为应用市场 |
| `meizu` | 魅族（大小写都行） | 魅族应用商店 |

产出一般是一个 `区服名-V.x.x.x.7z` 单包，**超过 2GB 才会自动退回分卷**。

### ⚠️⚠️⚠️ 注意！！！
- **OPPO**、**荣耀**暂时还不能自动取链，请自行下载安装包，上传网盘后把直链填进 `下载链接`。网盘建议使用[钛盘](https://tmp.link)来获取下载直链
- 自动取链是现抓页面，商店改版或接口变动时可能失效；真失效了把 `download_url` 填上，照样能构建
- 大包在部分 CDN 上会中途断流，脚本已经做了断点续传、分段并发，还有"低于 20KB/s 撑满 30 秒就自己断开重连"，看到某段停在原地不用管，它会重连接着下

### 台服 / 外服（XAPK）

台服、国际服、日服、韩服走的是另一个工作流：**XAPK AzurLane JMBQ Build Work**。

它只有一个输入 `region`，是下拉选项，从 `TW`、`EN`、`JP`、`KR` 里选一个就行，没有 `download_url` 那一栏——包体会按所选区服自己处理。

产出同样是 `区服-V.x.x.x.7z`，超过 2GB 才退回分卷。

韩服能构建出来，但装完大概率卡在启动界面（见下面「已知问题」），心里有个数就行。

### 各渠道服官方下载地址

<div align="center" style="margin: 10px 0;">
  <a href="https://game.bilibili.com/blhx"><img src="images/bilibili.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://app.mi.com/details?id=com.bilibili.blhx.mi"><img src="images/xiaomi.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://sj.qq.com/appdetail/com.tencent.tmgp.bilibili.blhx"><img src="images/yingyongbao.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://www.9game.cn/search/?keyword=%E7%A2%A7%E8%93%9D%E8%88%AA%E7%BA%BF"><img src="images/jiuyou.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://game.vivo.com.cn/#/detail/56580"><img src="images/vivo.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://a.4399.cn/game-id-107008.html"><img src="images/4399.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://game.oppomobile.com/about/index2.html"><img src="images/oppo.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://app.so.com/detail/index?pname=com.bilibili.blhx.qihoo&id=3804929"><img src="images/360.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://game.mlinkapp.com/game/detail/3162763?contentId=3162763"><img src="images/meizu.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://3g.lenovomm.com/redsea/com.bilibili.blhx.lenovo"><img src="images/lenovo.svg" width="50" style="margin: 0 5px;"></a>
  <a href="https://www.honor.com/cn/tech/honor-app-market"><img src="images/honor.svg" width="50" style="margin: 0 5px;"></a>
</div>

---
## 项目目录
```

├── 📁 .github
│   └── 📁 workflows
│       ├── ⚙️ main.yml
│       └── ⚙️ xapk.yml
├── 📁 images
├── 📁 key
│   ├── 📄 testkey.pk8
│   └── 📄 testkey.x509.pem
├── 📁 MTDataFilesProvider
├── ⚙️ .gitignore
├── 📝 README.md
├── 📝 RELEASE_NOTES.md
└── 📄 merge_build.sh  # 构建脚本

```

---
## 预览
![Screenshot_2025-11-23-09-17-23-266_com bilibili azurlane](https://github.com/user-attachments/assets/3d57e120-2444-4a6d-8e0c-afb44f76a9b8)
<img width="1600" height="900" alt="DD116534BE113DC47D7DA3D253167650" src="https://github.com/user-attachments/assets/5b62fabc-caea-4868-8710-8f5a7e18403c" />

---
## 🚧 已知问题
以下问题将不会被解决：

- **韩服**：启动无响应，可能触发反作弊机制。
- **华为服**：启动界面卡顿，疑似由于签名验证问题导致HMS Core初始化失败。

---
## 📚 致谢

1. [JMBQ01/azurlan](https://github.com/JMBQ01/azurlan)  
2. [n0k0m3/PerseusCI](https://github.com/n0k0m3/PerseusCI)
3. [L-JINBIN/MTDataFilesProvider](https://github.com/L-JINBIN/MTDataFilesProvider)
---

## 📊 Star历史

[![Star History Chart](https://api.star-history.com/svg?repos=Chtholly344/AL-Build&type=Date)](https://star-history.com/#Chtholly344/AL-Build&Date)
