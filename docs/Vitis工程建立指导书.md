# Vitis 工程建立指导书（ZYNQ_MINI + PainterEngine GPU）

本指导书说明如何在 **Vitis 2024.2** 中建立 **standalone（裸机）** 应用工程，
编译并运行移植后的 PainterEngine FPGA GPU demo（800×480 RGB888 经 VDMA → DVI/HDMI 输出）。

> 前提：已经用 `doc/vivado/scripts/build_zynq_mini.tcl` 生成了
> `doc/vivado/prj/design_1_wrapper.xsa`（硬件平台文件，已含 bitstream）。

---

## 0. 硬件与资源一览（重要）

| 项目 | 内容 |
|------|------|
| FPGA 芯片 | Zynq-7010（xc7z010clg400-1，400 脚 CLG400 封装） |
| DDR3 | 单颗 16-bit DDR3（MT41J256M16HA-125），起始地址 `0x00100000`，容量 512MB |
| 调试串口 | **UART1，PS MIO48/49**，115200-8-N-1（板载 CH340） |
| HDMI | DVI_Transmitter（TMDS_33 差分），800×480@约 62.5Hz |

软件侧（PS）外设地址（由 .xsa 自动生成到 `xparameters.h`）：

| 外设 | 基地址 |
|------|--------|
| `XPAR_AXI_VDMA_0_BASEADDR` | `0x43000000` |
| `XPAR_PAINTERENGINE_GPU_0_BASEADDR` | `0x60000000` |
| `XPAR_PS7_DDR_0_BASEADDRESS` | `0x00100000` |

内存布局（软件里硬编码，需与 `PX_GPU.h` / `UserConfig.cmake` 一致）：

| 区域 | 地址 | 说明 |
|------|------|------|
| 程序/堆栈 | `0x00100000` 起 | lscript.ld 链接脚本 |
| 帧缓存 1 | `0x00100000 + 0x800000` = `0x00900000` | VDMA 前台缓冲 |
| 帧缓存 2 | `0x00100000 + 0xA00000` = `0x00B00000` | VDMA 后台缓冲 |
| 运行时内存池 | `0x10000000`（64MB） | `PX_GPU_RUNTIME_START` |

---

## 1. 准备 PainterEngine 源码

本工程需要 PainterEngine 的 `core/`、`kernel/`、`runtime/` 目录。
本机已有一份，路径为：

```text
/home/tsering/Documents/Technical/PainterEngine
```

如果你把 PainterEngine 放在别处，请记下它的根目录（下面叫 `PAINTERENGINE_DIR`）。

---

## 2. 用 Vitis 建立硬件平台工程（Platform）

1. 启动 Vitis 2024.2，选择/新建一个 **工作区目录（workspace）**。
2. 菜单 **File → New Component → Platform Project**（或欢迎页 **Create Platform Component**）。
3. 名称随意，例如 `zynq_mini_platform`。
4. 关键一步：在 **“From Hardware Specification (.xsa)”** 处，
   选择我们生成的 XSA 文件：

   ```text
   <你的工程>/doc/vivado/prj/design_1_wrapper.xsa
   ```

5. 一路 Next，Operating System 选 **standalone**，处理器选 **ps7_cortexa9_0**。
6. Finish。Vitis 会自动解析 XSA，生成 BSP（板级支持包）。

> 这一步会生成 `xparameters.h`，其中包含 `XPAR_AXI_VDMA_0_BASEADDR`、
> `XPAR_PAINTERENGINE_GPU_0_BASEADDR`、`XPAR_PS7_UART_1_BASEADDR` 等。

---

## 3. 建立应用工程（Application）

1. 菜单 **File → New Component → Application Project**（**Empty Application(C)**）。
2. Platform 选择上面建立的 `zynq_mini_platform`，Domain 选 `standalone_ps7_cortexa9_0`。
3. Finish，得到一个空应用工程（含 `src/` 目录）。

---

## 4. 导入移植好的代码

把 `doc/vitis/` 目录下的文件复制进应用工程，结构如下：

```text
<app>/
├── main.c                          # 应用主程序（已加 UART 调试打印）
├── bunny.h                         # 3D 模型数据
└── src/
    ├── CMakeLists.txt              # 构建脚本（含 core/kernel 源、宏定义）
    ├── UserConfig.cmake            # 用户配置（PX_GPU_ENABLE / 内存池地址）
    ├── Empty_applicationExample.cmake
    ├── lscript.ld                  # 链接脚本
    └── app.yaml                    # Vitis 应用模板配置（不能缺！）
```

对应关系（注意：`main.c`/`bunny.h` 在应用根目录，其余都在 `src/` 里）：

| 源文件（doc/vitis/...） | 目标位置 |
|--------------------------|----------|
| `main.c`                 | `<app>/main.c` |
| `bunny.h`                | `<app>/bunny.h` |
| `src/CMakeLists.txt`     | `<app>/src/CMakeLists.txt`（覆盖） |
| `src/UserConfig.cmake`   | `<app>/src/UserConfig.cmake`（覆盖） |
| `src/Empty_applicationExample.cmake` | `<app>/src/Empty_applicationExample.cmake`（覆盖） |
| `src/lscript.ld`         | `<app>/src/lscript.ld`（覆盖） |
| `src/app.yaml`           | `<app>/src/app.yaml`（覆盖，改 `domain_path`） |

---

## 5. 修改 `src/CMakeLists.txt` 中的 PainterEngine 路径

打开 `src/CMakeLists.txt`，把这一行改成你本机 PainterEngine 根目录：

```cmake
set(PAINTERENGINE_DIR /home/tsering/Documents/Technical/PainterEngine)
```

> 该脚本会用 `aux_source_directory` 把 `core/`、`kernel/` 下所有 `.c` 加入编译，
> 并通过 `include_directories` 把 `core/`、`kernel/`、`runtime/` 加入头文件搜索路径。

---

## 6. 确认关键宏定义（`src/UserConfig.cmake`）

`src/UserConfig.cmake` 里已经配好了两个**必须**的宏：

```cmake
set(USER_COMPILE_DEFINITIONS
"PX_GPU_ENABLE"                 # 使能 FPGA GPU 驱动（PX_GPU.c）
"PX_GPU_RUNTIME_START=0x10000000"   # 64MB 运行时内存池起始地址
)
```

说明：

- `PX_GPU_ENABLE`：`core/PX_GPU.h` 中默认是注释掉的，必须通过这里 `-D` 打开，
  否则 `PX_GPU_Initialize()` 等函数不会编译，main.c 会报未定义。
- `PX_GPU_RUNTIME_START`：PainterEngine 内存池基址（`main.c` 里
  `cache=(px_byte *)PX_GPU_RUNTIME_START;` 使用），取值 `0x10000000`（256MB 处，64MB 连续空间）。
- 颜色格式 `PX_COLOR_FORMAT_RGBA` 已在 `core/PX_Typedef.h` 里定义，无需额外设置。

---

## 7. 编译

1. 选中应用工程，点 **Build**（锤子图标）。
2. 首次编译会先编译 BSP，再编译 PainterEngine 全部源码，耗时几分钟。
3. 成功后生成 `<app>/build/<app>.elf`。

---

## 8. 上板运行与串口调试

1. 用 **JTAG USB** 连接开发板（同时也是供电）。
2. 用板载 **串口 USB（CH340）** 连电脑，打开串口终端：
   - 波特率 **115200**，8 数据位、无校验、1 停止位（115200-8-N-1）。
   - 设备一般为 `/dev/ttyUSB0` 或 Windows 下的 COMx。
3. 在 Vitis 里 **Run As → Launch on Hardware (Single Application Debug)**，
   Vitis 会先把 bitstream 下载到 FPGA，再加载运行 ELF。
4. 正常时串口会打印：

   ```text
   ============================================
    PainterEngine FPGA GPU  (ZYNQ_MINI)
   ============================================
   [OK] GPU initialized, framebuffer 800x480 RGB888
   ```

5. 此时 HDMI 接显示器，应能看到 PainterEngine 的 3D bunny / 粒子 / 三角形演示，
   左上角有 FPS 显示。

### 8.1 常见问题排查

| 现象 | 排查方向 |
|------|----------|
| 串口无任何输出 | ① 确认 PS UART1(MIO48/49) 已使能（本 XSA 已配好）；② 串口线/波特率；③ 是否真的下载了 bitstream |
| 打印 `[ERROR] GPU initialize failed!` | GPU IP 读不到 `0x31415930` 版本号：检查 `0x60000000` 地址映射、PL 是否已配置、100MHz 时钟/复位 |
| 花屏/黑屏 | 检查 HDMI 引脚、分辨率 800×480、VDMA 帧缓冲地址 |
| 编译报 `PX_GPU_Initialize` 未定义 | `PX_GPU_ENABLE` 宏没加上（见第 6 节） |
| 编译报 `PX_GPU_RUNTIME_START` 未定义 | 同上，宏没加上 |
| 报 `Could not find valid template .../src` 或 `Failed to write the cmake file` | 应用 `src/` 里缺 `app.yaml`（模板配置）或 `CMakeLists.txt` 为空——按第 4 节把 `app.yaml`/`CMakeLists.txt` 补全即可 |

---

## 9. 若要改用 SD 卡启动（可选）

1. 生成 BOOT.bin（FSBL + bitstream + app.elf），工具为 Vitis 的 **Create Boot Image**。
2. 把 BOOT.bin 放进 FAT32 格式的 TF 卡，开发板拨码切到 **SD0 启动**。
3. 上电即自动运行。

> ZYNQ_MINI 的 SD0 在 PS MIO40-45（1.8V），QSPI 在 MIO1-6。本工程默认使用 JTAG 下载，
> 无需额外配置启动方式。

---

## 附录：本移植相较原工程的关键改动

1. **芯片封装**：原工程 `xc7z020clg484-1` → 本工程 **`xc7z010clg400-1`**（ZYNQ_MINI 是 400 脚）。
2. **DDR**：16-bit DDR3（MT41K256M16 RE-125，与板上 MT41J256M16HA-125 兼容，DDR3-1066）。
3. **调试串口**：使能 **UART1 @ MIO48/49**（原工程 UART 未使能）。
4. **HDMI 引脚**：重映射到 ZYNQ_MINI 的 HDMI 引脚，并新增 `hdmi_out_en_0`（H18）驱动 HDMI +5V 输出使能。
5. **DVI IP**：去掉了依赖第三方接口定义文件 `if/TMDS.xml` 的自定义 TMDS 总线，
   改为 4 组差分引脚直连（等效功能，避免 Vivado 2024.2 找不到该接口定义）。
