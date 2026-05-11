# APK Build Guide - EE Offline Book Chatbot

Is project mein Flutter app ka complete source code hai. APK banane ke liye Flutter/Android SDK required hota hai.

## Easy Method: GitHub Actions

1. GitHub par new repository banao.
2. Is zip ke tamam files repository mein upload karo.
3. GitHub repo mein Actions tab open karo.
4. `Build Android APK` workflow run karo.
5. Build complete hone ke baad Artifacts mein `EE-Offline-Book-Chatbot-APK` download karo.
6. Us artifact ke andar `app-release.apk` milega.
7. APK phone mein install karo.

## Local Method

```bash
flutter create .
flutter pub get
flutter build apk --release
```

APK location:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Note

Scanned PDFs ke liye OCR add karna padega. Text-based PDF, DOCX, TXT, MD files current app support karta hai.
