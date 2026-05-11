# EE Offline Book Chatbot

An offline Android/Flutter chatbot for Electrical Engineering books.

## What it does

- Upload PDF, DOCX, TXT, or Markdown books.
- Extract text locally on the phone.
- Split book text into searchable chunks.
- Ask questions in a chat screen.
- Get answers from uploaded books with book/page sources.
- Works without internet after the app is installed.

## Current version

This is a complete offline extractive-QA/RAG starter app. It does not call any online API. It searches your uploaded books locally and composes an answer from the most relevant chunks. A local LLM engine such as MLC LLM or llama.cpp can be added later if you want fully generative answers.

## Folder structure

```text
ee_offline_book_chatbot/
├── pubspec.yaml
├── analysis_options.yaml
├── README.md
├── assets/
└── lib/
    └── main.dart
```

## How to run

1. Install Flutter SDK and Android Studio.
2. Create platform files if they are missing:

```bash
flutter create .
```

3. Get packages:

```bash
flutter pub get
```

4. Run on Android phone/emulator:

```bash
flutter run
```

5. Build APK:

```bash
flutter build apk --release
```

The APK will be created in:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Supported files

- PDF: extracted with Syncfusion Flutter PDF.
- DOCX: extracted locally from `word/document.xml` inside the DOCX archive.
- TXT/MD: read directly.

## Notes

- Scanned PDFs need OCR. This starter app handles text-based PDFs.
- For scanned books, add an offline OCR engine such as Google ML Kit Text Recognition or Tesseract.
- For fully AI-generated explanations, add a local LLM runtime. Keep the retrieval/search code and pass top chunks into the model prompt.

## Suggested local LLM prompt

```text
You are an Electrical Engineering tutor.
Answer only from the provided book context.
If the answer is not in the context, say you cannot find it in the uploaded books.
Explain clearly and include source book and page numbers.
```
