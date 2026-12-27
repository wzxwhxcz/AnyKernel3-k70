# ZXC / zstd-lz4 改动 (2026-12-28)
- patches/zxc-zram-module/: crypto_zxc.ko 源码 (crypto comp 算法 "zxc", level clamp 1-3)
  + FurLC/ZRAM-Module 形态打包 (zram/zram.ko + config.prop + service.sh)
  + build-zxc-module.sh (clone hellobertrand/zxc@970603c, 上游 shim staging)
- workflow 开关 use_zxc / use_zstd_lz4_612 (kernel-a13-5-15.yml + build.yml 三处同步)
- zstd/lz4 来源 lucker6/ayn-thor-gki-kernel; 版本偏差 zstd 1.5.7 from v6.15 (非 6.12 的 1.5.6), LZ4 v1.11.1
- 风险: .ko 需与运行内核 vermagic/KMI 一致; bazel 构建后 common/ 生成头文件位置待实测
