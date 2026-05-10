#!/bin/bash
set -e

# ============================================================
# Reader Companion — sherpa-onnx iOS 集成脚本 (使用 curl 替代 wget)
# 运行方式: cd /Users/wf/t2s && bash setup-sherpa-onnx.sh
# ============================================================

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
SHERPA_SRC="${PROJECT_DIR}/.sherpa-build/sherpa-onnx"
FRAMEWORK_DIR="${PROJECT_DIR}/Frameworks"
MODEL_DIR="${PROJECT_DIR}/ReaderCompanion/Resources/SherpaModels"

echo "============================================"
echo "  sherpa-onnx iOS 集成脚本"
echo "============================================"

# Step 0: Check cmake
if ! command -v cmake &> /dev/null; then
    echo ""
    echo "❌ cmake 未安装。请先运行:"
    echo "  sudo chown -R $(whoami) /opt/homebrew && brew install cmake"
    exit 1
fi
echo "✅ cmake: $(cmake --version | head -1)"

# Step 0.5: Install wget via brew if missing, or use curl
DOWNLOAD_CMD="curl -L -o"
if command -v wget &> /dev/null; then
    DOWNLOAD_CMD="wget -c -O"
fi
echo "✅ 下载工具: $(echo $DOWNLOAD_CMD | awk '{print $1}')"

# Step 1: Clone sherpa-onnx
echo ""
echo ">>> Step 1: 克隆 sherpa-onnx..."
if [ ! -d "${SHERPA_SRC}" ]; then
    mkdir -p "${PROJECT_DIR}/.sherpa-build"
    git clone --depth 1 https://github.com/k2-fsa/sherpa-onnx.git "${SHERPA_SRC}"
else
    echo "  已存在，跳过克隆"
fi

# Step 2: Download onnxruntime xcframework (replacing wget with curl)
echo ""
echo ">>> Step 2: 下载 onnxruntime..."
ONNX_VERSION="1.17.1"
ONNX_DIR="${SHERPA_SRC}/build-ios/ios-onnxruntime/${ONNX_VERSION}"
mkdir -p "${ONNX_DIR}"

if [ ! -f "${ONNX_DIR}/onnxruntime.xcframework/ios-arm64/onnxruntime.a" ]; then
    ONNX_URL="https://github.com/csukuangfj/onnxruntime-libs/releases/download/v${ONNX_VERSION}/onnxruntime.xcframework-${ONNX_VERSION}.tar.bz2"
    ONNX_TAR="${ONNX_DIR}/onnxruntime.xcframework-${ONNX_VERSION}.tar.bz2"
    
    if [ ! -f "${ONNX_TAR}" ]; then
        echo "  下载 onnxruntime ${ONNX_VERSION}..."
        $DOWNLOAD_CMD "${ONNX_TAR}" "${ONNX_URL}"
    fi
    
    echo "  解压..."
    cd "${ONNX_DIR}"
    tar xf "onnxruntime.xcframework-${ONNX_VERSION}.tar.bz2"
    rm -f "onnxruntime.xcframework-${ONNX_VERSION}.tar.bz2"
    
    # Create symlink expected by build-ios.sh
    cd "${SHERPA_SRC}/build-ios/ios-onnxruntime"
    ln -sf "${ONNX_VERSION}/onnxruntime.xcframework" .
    
    echo "  ✅ onnxruntime.xcframework 就绪"
else
    echo "  已存在，跳过"
fi

# Step 3: Build sherpa-onnx for iOS
echo ""
echo ">>> Step 3: 编译 sherpa-onnx.xcframework（约 10-15 分钟）..."
cd "${SHERPA_SRC}"

if [ ! -d "build-ios/sherpa-onnx.xcframework" ]; then
    # Run the official build script now that onnxruntime is in place
    bash build-ios.sh
    echo "  ✅ sherpa-onnx.xcframework 编译完成"
else
    echo "  已编译，跳过"
fi

# Step 4: Copy xcframeworks to project
echo ""
echo ">>> Step 4: 复制 xcframework 到工程..."
mkdir -p "${FRAMEWORK_DIR}"
cp -R "${SHERPA_SRC}/build-ios/sherpa-onnx.xcframework" "${FRAMEWORK_DIR}/"
cp -R "${SHERPA_SRC}/build-ios/ios-onnxruntime/onnxruntime.xcframework" "${FRAMEWORK_DIR}/"
echo "  → ${FRAMEWORK_DIR}/sherpa-onnx.xcframework"
echo "  → ${FRAMEWORK_DIR}/onnxruntime.xcframework"

# Step 5: Download TTS model
echo ""
echo ">>> Step 5: 下载 MeloTTS zh_en 模型..."
if [ ! -d "${MODEL_DIR}" ] || [ ! -f "${MODEL_DIR}/model.onnx" ]; then
    mkdir -p "${MODEL_DIR}"
    cd "${PROJECT_DIR}/.sherpa-build"
    
    MODEL_ARCHIVE="vits-melo-tts-zh_en.tar.bz2"
    MODEL_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/${MODEL_ARCHIVE}"
    
    if [ ! -f "${MODEL_ARCHIVE}" ] && [ ! -d "vits-melo-tts-zh_en" ]; then
        echo "  下载模型..."
        $DOWNLOAD_CMD "${MODEL_ARCHIVE}" "${MODEL_URL}"
        tar xf "${MODEL_ARCHIVE}"
    fi
    
    # Copy model files to Resources
    cp -f vits-melo-tts-zh_en/model.onnx "${MODEL_DIR}/"
    cp -f vits-melo-tts-zh_en/lexicon.txt "${MODEL_DIR}/"
    cp -f vits-melo-tts-zh_en/tokens.txt "${MODEL_DIR}/"
    cp -f vits-melo-tts-zh_en/date.fst "${MODEL_DIR}/" 2>/dev/null || true
    cp -f vits-melo-tts-zh_en/number.fst "${MODEL_DIR}/" 2>/dev/null || true
    cp -f vits-melo-tts-zh_en/phone.fst "${MODEL_DIR}/" 2>/dev/null || true
    echo "  ✅ 模型文件复制到 ${MODEL_DIR}/"
else
    echo "  模型已存在，跳过"
fi

echo ""
echo "============================================"
echo "  ✅ 完成！"
echo "============================================"
echo ""
echo "接下来请在 Xcode 中手动操作："
echo ""
echo "1. 将以下 xcframeworks 拖入 Xcode → Target → General → Frameworks:"
echo "   ${FRAMEWORK_DIR}/sherpa-onnx.xcframework"
echo "   ${FRAMEWORK_DIR}/onnxruntime.xcframework"
echo ""
echo "2. 将 ${MODEL_DIR} 下的所有文件"
echo "   添加到 Build Phases → Copy Bundle Resources"
echo ""
echo "3. 构建并运行 (Cmd+R)"
echo ""
