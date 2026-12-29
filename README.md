# ATOM Creator — public release downloads

This repository distributes immutable, hash-verified offline model assets and test APK releases for ATOM Creator. It contains **no proprietary app source, signing keys, user audio, videos, or user data**. Models originate from the public upstream repositories below. Preserve upstream attribution; models are unmodified (only release asset filenames differ). The app downloads each file directly from GitHub Releases, verifies the exact size and SHA-256, and stores it locally. No GitHub token, cloud inference, or API key is required from users. Model assets are kept in versioned releases, not Git history or paid LFS.

## Model set `models-v1`

- Nara Mini v1 by Nara contributors, four Burmese/English preset voice packs (Shoon, Thazin, Ko Banyar, Htet Myat), Apache-2.0. [Source and model card](https://huggingface.co/YeeNyunn/nara-mini-v1), [author](https://naraaudio.app). Includes license/notice here. Kokoro by hexgrad and VoxCPM2 by OpenBMB are credited as upstream. No claim to own the pretrained model.
- Pocket TTS by Kyutai, English reference-conditioned voice-cloning weights, CC BY 4.0. Converted ONNX by k2-fsa/Sherpa; [source](https://huggingface.co/csukuangfj2/sherpa-onnx-pocket-tts-int8-2026-01-26), [upstream](https://github.com/kyutai-labs/pocket-tts). Use only voices you own or have explicit permission to reproduce. License included.
- Burmese ASR by freococo, ONNX export by thura2, Apache-2.0. [Source](https://huggingface.co/thura2/freococo-myanmar-asr-onnx), [original model](https://huggingface.co/freococo/myanmar_asr). 
- Experimental Burmese Qwen 1.5B SFT v2 by URajinda, GGUF quantized by mradermacher, Apache-2.0. [Source](https://huggingface.co/mradermacher/Qwen-1.5B-Burmese-SFT-v2-GGUF), [original](https://huggingface.co/URajinda/Qwen-1.5B-Burmese-SFT-v2). Output quality not certified; review AI drafts.

`models.json` lists exact byte count, SHA-256 and original source for each file. Model-only total is 2,022,513,095 bytes; install only the packs required. This is an engineering preview, not a paid or production release. Android APK signing/phone runtime and model quality are distinct checks. No entitlement billing implemented. Updates are explicitly initiated by the user and APKs are checked against the installed package and signing certificate before Android's own installation confirmation.
