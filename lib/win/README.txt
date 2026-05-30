音频驱动生成艺术游戏编辑器 — 运行时依赖
======================================

此目录需放置以下 Windows 动态链接库：

必选 DLL（编辑器运行必需）:
 1. libsndfile-1.dll   — 音频解码库 (MP3/WAV/FLAC/OGG)
 2. libfftw3-3.dll     — 快速傅立叶变换库

可选 DLL:
 3. lua51.dll          — LuaJIT 2.1 运行时（仅当 LÖVE2D 未自带时需要）

下载来源:
  - libsndfile: https://github.com/libsndfile/libsndfile/releases
  - FFTW3:      http://www.fftw.org/install/windows.html
  - LuaJIT:     https://luajit.org/download.html

安装方式:
  1. 将上述 3 个 DLL 复制到此目录 (lib/win/)
  2. 或复制到 LÖVE2D 可执行文件同目录
  3. 或复制到 C:\Windows\System32\

注意: 若未找到这些 DLL，编辑器将自动降级到 LÖVE2D 原生音频 API
      和合成频谱模式，无需 FFI，但音频分析精度会降低。
