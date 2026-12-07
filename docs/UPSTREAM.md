# 上游依赖（本项目不包含的二进制）

本仓库**只包含**我们自己写的编排脚本与文档。以下文件属于上游项目，版权与许可归其原作者，请自行获取：

| 文件 | 用途 | 来源 |
|---|---|---|
| `ea0.apk` | 载体 App（`com.gc.p2`，内含 `libp2probe.so`） | [lokkl-LZY/oppowatch2-root](https://github.com/lokkl-LZY/oppowatch2-root) |
| `boot_wifiadb_v7_policy_a92.img` | 打过补丁的 A.92 boot（33,554,432 B，md5 `ab62f167eab2983a43bd419af600c9a3`） | 同上 |
| `magiskpolicy_arm32` | 放开 `setenforce` 的开机钩子依赖（md5 `bfeaa0843da89d4038e1432ed3412195`） | 同上 |
| `recovery_原厂_A92.img` | 原厂 recovery（回滚 recovery 用） | 同上 |

校验方法：

```bash
md5sum boot_wifiadb_v7_policy_a92.img   # ab62f167eab2983a43bd419af600c9a3
md5sum magiskpolicy_arm32               # bfeaa0843da89d4038e1432ed3412195
md5sum ea0.apk                          # 4af0b2c5283ab616da0a8c049f567105
```

上游项目采用 Apache-2.0。若你需要完整的"一键"流程（自动检测固件、自动刷 TWRP、recovery 维护通道），直接用上游仓库即可，本仓库只是把它在本机跑通的过程固化下来，并补上了几处实测得到的关键细节。
