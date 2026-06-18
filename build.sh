#!/bin/bash
set -e

CLI_NAME="iconclip"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SWIFT_SRC="$SCRIPT_DIR/IconClipper.swift"
CLI_BIN="$SCRIPT_DIR/$CLI_NAME"

SDK="$(xcrun --show-sdk-path)"
ARCH="$(uname -m)"
TARGET="$ARCH-apple-macos15.0"

echo "=== 开始编译 iconcli ==="
if [ ! -f "$SWIFT_SRC" ]; then
    echo "[错误] 找不到源码文件: $SWIFT_SRC"
    exit 1
fi

# 编译优化：开启 -O 优化选项
swiftc -O \
    -sdk "$SDK" \
    -target "$TARGET" \
    -framework SwiftUI \
    -framework AppKit \
    "$SWIFT_SRC" \
    -o "$CLI_BIN"

echo "--------------------------------------------------"
echo "[构建成功] 独立可执行文件已生成:"
echo "路径: $CLI_BIN"
echo "您可以直接运行它，或将它移动到 /usr/local/bin/ 下全局使用。"
echo "--------------------------------------------------"