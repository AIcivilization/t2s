# SherpaModels 放置说明

这个目录用于放置本地 TTS 模型文件。模型体积较大，不上传到 GitHub。

当前代码会在 App Bundle 的 `SherpaModels` 子目录中查找这些文件：

- `model.onnx`
- `voices.bin`
- `tokens.txt`
- `espeak-ng-data/`
- `lexicon-zh.txt`
- `lexicon-us-en.txt`
- `dict/`
- `date-zh.fst`
- `phone-zh.fst`
- `number-zh.fst`

如果这些文件不存在，`SherpaTTSService` 会自动禁用本地模型朗读，播放链路回退到 iOS 系统朗读。

恢复本地模型时，把模型文件放回本目录，并确认 Xcode 工程的资源引用仍指向 `ReaderCompanion/Resources/SherpaModels`。
