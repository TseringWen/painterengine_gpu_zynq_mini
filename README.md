# PainterEngine FPGA GPU — ZYNQ_MINI 移植

[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![FPGA](https://img.shields.io/badge/FPGA-Zynq--7010-important.svg)]()
[![Vivado](https://img.shields.io/badge/Vivado-2024.2-orange.svg)]()
[![Vitis](https://img.shields.io/badge/Vitis-2024.2-orange.svg)]()

把 [PainterEngine](https://github.com/matrixcascade/PainterEngine) 的 FPGA GPU 加速渲染核移植到 **小熊猫学堂 ZYNQ_MINI（REVB）** 开发板上的完整工程。

- **PL 侧（FPGA）**：`painterengine_gpu` 自研 GPU IP（三角形光栅化 / 纹理渲染 / 颜色转换 / DMA）+ AXI VDMA + v_tc + v_axi4s_vid_out + DVI 发送器，实现 800×480 RGB888 HDMI 输出。
- **PS 侧（ARM）**：PainterEngine 运行时 + 3D 模型演示（旋转三角形 / 粒子系统 / Stanford bunny 3D 模型）。

## 硬件平台

| 项目 | 内容 |
|------|------|
| 开发板 | 小熊猫学堂 ZYNQ_MINI（REVB） |
| 主芯片 | Zynq-7010（`xc7z010clg400-1`，400 脚 CLG400） |
| DDR3 | 单颗 16-bit DDR3（MT41J256M16HA-125），512MB |
| 调试串口 | UART1 @ PS MIO48/49，115200-8-N-1 |
| 显示输出 | HDMI（DVI_Transmitter，TMDS_33 差分），800×480 |

## 功能演示

上板后串口打印：

```text
============================================
 PainterEngine FPGA GPU  (ZYNQ_MINI)
============================================
[OK] GPU initialized, framebuffer 800x480 RGB888
```

HDMI 输出循环演示：**旋转半透明三角形 → 黑色背景粒子系统 → 3D bunny 模型**。

## 目录结构

```text
painterengine_gpu_zynq_mini/
├── README.md                  # 本文件
├── vivado/                    # PL（FPGA）工程
│   ├── gpu_ip/                #   GPU RTL（13 个模块）+ DVI 发送器 IP
│   ├── constraints/           #   ZYNQ_MINI HDMI 引脚约束
│   └── scripts/               #   一键重建脚本（BD + 综合 + 实现 + 出 bit/xsa）
├── vitis/                     # PS（ARM）工程源码
│   ├── main.c                 #   应用主程序（含 UART 调试打印）
│   ├── bunny.h                #   3D 模型数据（已修复 NaN 纹理坐标）
│   ├── title_data.h           #   标题图数据（备用）
│   └── src/                   #   Vitis 应用模板（CMakeLists / UserConfig / 链接脚本）
├── prebuilt/                  # 预构建产物
│   ├── design_1_wrapper.bit   #   比特流
│   └── design_1_wrapper.xsa   #   Vitis 硬件平台文件（含 bitstream）
└── docs/                      # 文档
    ├── 02ZYNQ_MINI开发板硬件规格说明书.pdf
    ├── ZYNQ_MINI_REVB原理图.pdf
    ├── Vitis工程建立指导书.md   #   Vitis 建工程步骤
    └── 移植说明.md              #   移植改动清单
```

## 快速开始

### 1. 重建 PL（Vivado 2024.2）

```bash
cd vivado
vivado -mode tcl -source scripts/build_zynq_mini.tcl
```

脚本会自动建工程 → 建块设计 → 配置 PS7（16-bit DDR + UART1）→ 综合 → 实现 → 出 bitstream → 导出 `.xsa`。

> 或者直接使用 `prebuilt/design_1_wrapper.xsa` 和 `.bit`，跳过此步。

### 2. 建立 PS（Vitis 2024.2）

详见 [`docs/Vitis工程建立指导书.md`](docs/Vitis工程建立指导书.md)。

核心步骤：

1. 用 `prebuilt/design_1_wrapper.xsa` 建 **Platform** 工程；
2. 建 **Empty Application(C)** 工程；
3. 把 `vitis/main.c`、`bunny.h` 拷入应用 `src/`，用 `vitis/src/` 里的 `CMakeLists.txt`、`UserConfig.cmake` 覆盖；
4. 把 `CMakeLists.txt` 里的 `PAINTERENGINE_DIR` 改成你本机 PainterEngine 根目录；
5. Build → Run on Hardware。

### 3. 依赖

- [PainterEngine](https://github.com/matrixcascade/PainterEngine)（core / kernel / runtime，本工程只包含应用层代码，需另行 clone）
- Vivado 2024.2 / Vitis 2024.2

## 资源占用（xc7z010clg400-1，实现后）

| 资源 | 用量 | 总量 | 占比 |
|------|------|------|------|
| Slice LUTs | 6774 | 17600 | 38.49% |
| Slice Registers | 7863 | 35200 | 22.34% |
| Block RAM Tile | 3.5 | 60 | 5.83% |
| DSPs | 32 | 80 | 40.00% |

## 移植要点（相对上游 PainterEngine fpga_gpu 平台的改动）

1. **芯片封装**：`xc7z020clg484-1` → `xc7z010clg400-1`（ZYNQ_MINI 是 400 脚）；
2. **调试串口**：使能 UART1 @ MIO48/49（上游未使能）；
3. **HDMI 引脚**：重映射到 ZYNQ_MINI，新增 `hdmi_out_en_0`(H18) 驱动 HDMI +5V 输出使能；
4. **DVI IP**：去掉依赖第三方 `if/TMDS.xml` 接口定义的自定义 TMDS 总线，改为 4 组差分引脚直连；
5. **bunny 模型数据**：修复数据里 750 处 `-1.#QNAN`（Windows 风格 NaN）→ `0.0`，否则 OBJ 解析器失败；
6. **栈空间**：`Empty_applicationExample.cmake` 里栈/堆从 8KB 增大到 64KB（3D 解析器需要）。

## 许可证

- 本工程改动部分遵循 PainterEngine 的开源协议；PainterEngine 版权归其原作者所有。
- 开发板文档（`docs/` 下的 PDF）版权归小熊猫学堂，仅供学习参考。
