# Frameworks 放置说明

这个目录用于放置本地 TTS 运行库。运行库体积较大，不上传到 GitHub。

当前工程需要的本地运行库位置：

- `Frameworks/onnxruntime.xcframework`
- `Frameworks/sherpa-onnx.xcframework`

如果只使用 iOS 系统朗读，可以暂时不放这些运行库；如果重新启用 sherpa-onnx / Kokoro 本地 TTS，需要把两个 `.xcframework` 放回上述路径，并在 Xcode 中确认 framework search path 和链接设置有效。
