import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EEOfflineBookBotApp());
}

class EEOfflineBookBotApp extends StatelessWidget {
  const EEOfflineBookBotApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0B3D91),
      brightness: Brightness.light,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'EE Book Bot',
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7FB),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: Color(0xFF0B3D91),
          foregroundColor: Colors.white,
        ),
        cardTheme: CardThemeData(
          elevation: 1.5,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class BookDoc {
  BookDoc({
    required this.id,
    required this.title,
    required this.fileName,
    required this.filePath,
    required this.type,
    required this.createdAt,
    required this.totalPages,
    required this.chunkCount,
  });

  final String id;
  final String title;
  final String fileName;
  final String filePath;
  final String type;
  final String createdAt;
  final int totalPages;
  final int chunkCount;

  factory BookDoc.fromJson(Map<String, dynamic> json) => BookDoc(
        id: json['id'] as String,
        title: json['title'] as String,
        fileName: json['fileName'] as String,
        filePath: json['filePath'] as String,
        type: json['type'] as String,
        createdAt: json['createdAt'] as String,
        totalPages: json['totalPages'] as int,
        chunkCount: json['chunkCount'] as int,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'fileName': fileName,
        'filePath': filePath,
        'type': type,
        'createdAt': createdAt,
        'totalPages': totalPages,
        'chunkCount': chunkCount,
      };
}

class BookChunk {
  BookChunk({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.pageNumber,
    required this.text,
  });

  final String id;
  final String bookId;
  final String bookTitle;
  final int pageNumber;
  final String text;

  factory BookChunk.fromJson(Map<String, dynamic> json) => BookChunk(
        id: json['id'] as String,
        bookId: json['bookId'] as String,
        bookTitle: json['bookTitle'] as String,
        pageNumber: json['pageNumber'] as int,
        text: json['text'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'bookId': bookId,
        'bookTitle': bookTitle,
        'pageNumber': pageNumber,
        'text': text,
      };
}

class ChatMessage {
  ChatMessage({
    required this.role,
    required this.text,
    required this.createdAt,
    this.sources = const [],
  });

  final String role; // user or bot
  final String text;
  final String createdAt;
  final List<SearchHit> sources;
}

class SearchHit {
  SearchHit({
    required this.chunk,
    required this.score,
  });

  final BookChunk chunk;
  final double score;
}

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  late Directory _baseDir;
  late File _booksFile;
  late File _chunksFile;
  late Directory _booksDir;

  List<BookDoc> books = [];
  List<BookChunk> chunks = [];

  Future<void> init() async {
    _baseDir = await getApplicationDocumentsDirectory();
    _booksDir = Directory(p.join(_baseDir.path, 'uploaded_books'));
    if (!await _booksDir.exists()) {
      await _booksDir.create(recursive: true);
    }
    _booksFile = File(p.join(_baseDir.path, 'books.json'));
    _chunksFile = File(p.join(_baseDir.path, 'chunks.json'));
    await _load();
  }

  Future<void> _load() async {
    books = [];
    chunks = [];
    if (await _booksFile.exists()) {
      final raw = await _booksFile.readAsString();
      final list = jsonDecode(raw) as List<dynamic>;
      books = list.map((e) => BookDoc.fromJson(e as Map<String, dynamic>)).toList();
    }
    if (await _chunksFile.exists()) {
      final raw = await _chunksFile.readAsString();
      final list = jsonDecode(raw) as List<dynamic>;
      chunks = list.map((e) => BookChunk.fromJson(e as Map<String, dynamic>)).toList();
    }
  }

  Future<void> save() async {
    await _booksFile.writeAsString(jsonEncode(books.map((e) => e.toJson()).toList()));
    await _chunksFile.writeAsString(jsonEncode(chunks.map((e) => e.toJson()).toList()));
  }

  Future<String> copyBookIntoAppFolder(File source) async {
    final extension = p.extension(source.path).toLowerCase();
    final safeName = p.basenameWithoutExtension(source.path).replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_$safeName$extension';
    final destPath = p.join(_booksDir.path, fileName);
    await source.copy(destPath);
    return destPath;
  }

  Future<void> addBook(BookDoc book, List<BookChunk> newChunks) async {
    books.add(book);
    chunks.addAll(newChunks);
    await save();
  }

  Future<void> deleteBook(BookDoc book) async {
    books.removeWhere((b) => b.id == book.id);
    chunks.removeWhere((c) => c.bookId == book.id);
    final f = File(book.filePath);
    if (await f.exists()) {
      await f.delete();
    }
    await save();
  }

  Future<void> clearAll() async {
    books.clear();
    chunks.clear();
    if (await _booksDir.exists()) {
      await _booksDir.delete(recursive: true);
      await _booksDir.create(recursive: true);
    }
    await save();
  }
}

class DocumentImportResult {
  DocumentImportResult({
    required this.book,
    required this.chunks,
  });

  final BookDoc book;
  final List<BookChunk> chunks;
}

class DocumentImporter {
  static const int chunkWordCount = 650;
  static const int chunkOverlap = 90;

  Future<DocumentImportResult> importFile(File file) async {
    final db = AppDatabase.instance;
    final copiedPath = await db.copyBookIntoAppFolder(file);
    final ext = p.extension(file.path).toLowerCase();
    final title = _cleanTitle(p.basenameWithoutExtension(file.path));
    final bookId = DateTime.now().microsecondsSinceEpoch.toString();

    final pages = await _extractPages(File(copiedPath), ext);
    final chunks = <BookChunk>[];
    for (var i = 0; i < pages.length; i++) {
      final pageText = _normalizeText(pages[i]);
      if (pageText.trim().isEmpty) continue;
      final pageChunks = _chunkText(pageText, chunkWordCount, chunkOverlap);
      for (var j = 0; j < pageChunks.length; j++) {
        chunks.add(BookChunk(
          id: '${bookId}_${i + 1}_$j',
          bookId: bookId,
          bookTitle: title,
          pageNumber: i + 1,
          text: pageChunks[j],
        ));
      }
    }

    final book = BookDoc(
      id: bookId,
      title: title,
      fileName: p.basename(file.path),
      filePath: copiedPath,
      type: ext.replaceAll('.', '').toUpperCase(),
      createdAt: DateTime.now().toIso8601String(),
      totalPages: max(1, pages.length),
      chunkCount: chunks.length,
    );
    return DocumentImportResult(book: book, chunks: chunks);
  }

  Future<List<String>> _extractPages(File file, String ext) async {
    if (ext == '.pdf') {
      final bytes = await file.readAsBytes();
      final document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      final pages = <String>[];
      for (var i = 0; i < document.pages.count; i++) {
        final text = extractor.extractText(startPageIndex: i, endPageIndex: i);
        pages.add(text);
      }
      document.dispose();
      return pages;
    }

    if (ext == '.txt' || ext == '.md') {
      return [await file.readAsString()];
    }

    if (ext == '.docx') {
      final bytes = await file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final docFile = archive.files.firstWhere(
        (f) => f.name == 'word/document.xml',
        orElse: () => throw Exception('DOCX text file word/document.xml not found.'),
      );
      final xml = utf8.decode(docFile.content as List<int>);
      final text = _extractDocxText(xml);
      return [text];
    }

    throw Exception('Unsupported file type. Use PDF, DOCX, TXT, or MD.');
  }

  String _extractDocxText(String xml) {
    final buffer = StringBuffer();
    final paragraphRegex = RegExp(r'<w:p[\s\S]*?</w:p>');
    final textRegex = RegExp(r'<w:t[^>]*>([\s\S]*?)</w:t>');
    for (final para in paragraphRegex.allMatches(xml)) {
      final paragraphXml = para.group(0) ?? '';
      for (final match in textRegex.allMatches(paragraphXml)) {
        buffer.write(_xmlUnescape(match.group(1) ?? ''));
      }
      buffer.writeln();
    }
    return buffer.toString();
  }

  String _xmlUnescape(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'");

  String _cleanTitle(String input) {
    return input
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _normalizeText(String input) {
    return input
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  List<String> _chunkText(String text, int size, int overlap) {
    final words = text.split(RegExp(r'\s+')).where((w) => w.trim().isNotEmpty).toList();
    if (words.isEmpty) return [];
    if (words.length <= size) return [words.join(' ')];

    final result = <String>[];
    var start = 0;
    while (start < words.length) {
      final end = min(start + size, words.length);
      result.add(words.sublist(start, end).join(' '));
      if (end == words.length) break;
      start = max(0, end - overlap);
    }
    return result;
  }
}

class OfflineSearchEngine {
  static final Set<String> stopWords = {
    'the', 'is', 'are', 'a', 'an', 'of', 'to', 'and', 'or', 'in', 'on', 'for', 'with', 'by',
    'what', 'why', 'how', 'when', 'where', 'explain', 'define', 'tell', 'me', 'about', 'ka',
    'ki', 'ke', 'hy', 'hai', 'hain', 'kya', 'ko', 'se', 'main', 'mein', 'aur', 'ya', 'ye', 'wo',
  };

  List<SearchHit> search(String question, List<BookChunk> chunks, {int limit = 5}) {
    final queryTokens = _tokens(question).where((t) => !stopWords.contains(t)).toList();
    if (queryTokens.isEmpty) return [];
    final queryPhrase = question.toLowerCase().trim();

    final hits = <SearchHit>[];
    for (final chunk in chunks) {
      final textLower = chunk.text.toLowerCase();
      var score = 0.0;

      for (final token in queryTokens) {
        final count = _countOccurrences(textLower, token);
        if (count > 0) {
          score += 2.0 + log(count + 1);
        }
      }

      final titleLower = chunk.bookTitle.toLowerCase();
      for (final token in queryTokens) {
        if (titleLower.contains(token)) score += 1.5;
      }

      if (queryPhrase.length > 5 && textLower.contains(queryPhrase)) {
        score += 10.0;
      }

      final coverage = queryTokens.where((t) => textLower.contains(t)).length / queryTokens.length;
      score += coverage * 6.0;

      if (score > 0) hits.add(SearchHit(chunk: chunk, score: score));
    }

    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits.take(limit).toList();
  }

  List<String> _tokens(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 2)
        .toList();
  }

  int _countOccurrences(String text, String token) {
    var count = 0;
    var index = 0;
    while (true) {
      index = text.indexOf(token, index);
      if (index < 0) break;
      count++;
      index += token.length;
    }
    return count;
  }
}

class AnswerComposer {
  String compose(String question, List<SearchHit> hits) {
    if (hits.isEmpty) {
      return 'I cannot find this in your uploaded books. Try uploading the relevant book or ask using more exact subject words.';
    }

    final queryTokens = question
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 2 && !OfflineSearchEngine.stopWords.contains(w))
        .toSet();

    final buffer = StringBuffer();
    buffer.writeln('Answer from your uploaded books:');
    buffer.writeln();

    final chosenSentences = <String>[];
    for (final hit in hits.take(3)) {
      final sentences = _splitSentences(hit.chunk.text);
      final ranked = sentences.map((s) {
        final lower = s.toLowerCase();
        final score = queryTokens.where(lower.contains).length;
        return MapEntry(s, score);
      }).toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      for (final entry in ranked.take(2)) {
        final sentence = entry.key.trim();
        if (sentence.length > 35 && !chosenSentences.contains(sentence)) {
          chosenSentences.add(sentence);
        }
      }
    }

    if (chosenSentences.isEmpty) {
      chosenSentences.add(_shorten(hits.first.chunk.text, 650));
    }

    for (final sentence in chosenSentences.take(6)) {
      buffer.writeln('• ${_cleanSentence(sentence)}');
    }

    buffer.writeln();
    buffer.writeln('Sources:');
    final seen = <String>{};
    for (final hit in hits.take(5)) {
      final key = '${hit.chunk.bookTitle}-${hit.chunk.pageNumber}';
      if (seen.add(key)) {
        buffer.writeln('• ${hit.chunk.bookTitle}, page ${hit.chunk.pageNumber}');
      }
    }

    return buffer.toString().trim();
  }

  List<String> _splitSentences(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.split(RegExp(r'(?<=[.!?])\s+|\n+'));
  }

  String _cleanSentence(String sentence) {
    return sentence.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _shorten(String text, int maxChars) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= maxChars) return clean;
    return '${clean.substring(0, maxChars)}...';
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final db = AppDatabase.instance;
  final importer = DocumentImporter();
  final searchEngine = OfflineSearchEngine();
  final composer = AnswerComposer();
  final questionController = TextEditingController();
  final scrollController = ScrollController();

  bool loading = true;
  bool importing = false;
  int tab = 0;
  final messages = <ChatMessage>[
    ChatMessage(
      role: 'bot',
      text: 'Upload your Electrical Engineering books, then ask questions. I will answer offline using only your uploaded files.',
      createdAt: DateTime.now().toIso8601String(),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await db.init();
    setState(() => loading = false);
  }

  @override
  void dispose() {
    questionController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<void> _pickAndImport() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'txt', 'md'],
      );
      if (result == null || result.files.single.path == null) return;

      setState(() => importing = true);
      final importResult = await importer.importFile(File(result.files.single.path!));
      await db.addBook(importResult.book, importResult.chunks);

      if (!mounted) return;
      setState(() => importing = false);
      _showSnack('Book indexed: ${importResult.book.title}');
    } catch (e) {
      if (!mounted) return;
      setState(() => importing = false);
      _showSnack('Import failed: $e');
    }
  }

  void _ask() {
    final question = questionController.text.trim();
    if (question.isEmpty) return;
    questionController.clear();

    final hits = searchEngine.search(question, db.chunks, limit: 5);
    final answer = composer.compose(question, hits);

    setState(() {
      messages.add(ChatMessage(role: 'user', text: question, createdAt: DateTime.now().toIso8601String()));
      messages.add(ChatMessage(role: 'bot', text: answer, createdAt: DateTime.now().toIso8601String(), sources: hits));
    });

    Future.delayed(const Duration(milliseconds: 100), () {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _deleteBook(BookDoc book) async {
    await db.deleteBook(book);
    setState(() {});
    _showSnack('Deleted: ${book.title}');
  }

  Future<void> _clearAll() async {
    await db.clearAll();
    setState(() {});
    _showSnack('All books removed.');
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('EE Offline Book Chatbot'),
        actions: [
          IconButton(
            tooltip: 'Upload book',
            onPressed: importing ? null : _pickAndImport,
            icon: const Icon(Icons.upload_file),
          ),
        ],
      ),
      body: Column(
        children: [
          _HeroHeader(bookCount: db.books.length, chunkCount: db.chunks.length, importing: importing),
          Expanded(child: tab == 0 ? _buildChat() : _buildLibrary()),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chat'),
          NavigationDestination(icon: Icon(Icons.library_books_outlined), selectedIcon: Icon(Icons.library_books), label: 'Books'),
        ],
      ),
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: importing ? null : _pickAndImport,
              icon: const Icon(Icons.add),
              label: const Text('Upload'),
            )
          : null,
    );
  }

  Widget _buildChat() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            itemCount: messages.length,
            itemBuilder: (context, index) => _MessageBubble(message: messages[index]),
          ),
        ),
        _QuestionBox(controller: questionController, onAsk: _ask, enabled: db.chunks.isNotEmpty),
      ],
    );
  }

  Widget _buildLibrary() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Uploaded Books',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (db.books.isNotEmpty)
              TextButton.icon(
                onPressed: _clearAll,
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Clear all'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (db.books.isEmpty)
          const _EmptyLibraryCard()
        else
          ...db.books.map((book) => _BookCard(book: book, onDelete: () => _deleteBook(book))),
      ],
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.bookCount, required this.chunkCount, required this.importing});

  final int bookCount;
  final int chunkCount;
  final bool importing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B3D91), Color(0xFF0EA5E9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ask your electrical books offline',
              style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              importing
                  ? 'Indexing book... please wait.'
                  : '$bookCount books indexed • $chunkCount searchable chunks • Internet not required',
              style: const TextStyle(color: Colors.white70, fontSize: 13.5, fontWeight: FontWeight.w500),
            ),
            if (importing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(color: Colors.white, backgroundColor: Colors.white24),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuestionBox extends StatelessWidget {
  const _QuestionBox({required this.controller, required this.onAsk, required this.enabled});

  final TextEditingController controller;
  final VoidCallback onAsk;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onAsk(),
                decoration: InputDecoration(
                  hintText: enabled ? 'Ask: What is distance protection?' : 'Upload a book first...',
                  filled: true,
                  fillColor: const Color(0xFFF2F5F9),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: enabled ? onAsk : null,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
              ),
              child: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF0B3D91) : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: SelectableText(
          message.text,
          style: TextStyle(color: isUser ? Colors.white : const Color(0xFF152033), height: 1.35, fontSize: 14.5),
        ),
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.book, required this.onDelete});

  final BookDoc book;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F1FF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.menu_book_rounded, color: Color(0xFF0B3D91), size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 5),
                  Text('${book.type} • ${book.totalPages} pages • ${book.chunkCount} chunks', style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5)),
                ],
              ),
            ),
            IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline), color: Colors.red.shade700),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibraryCard extends StatelessWidget {
  const _EmptyLibraryCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.upload_file, size: 60, color: Color(0xFF0B3D91)),
            const SizedBox(height: 14),
            Text('No books yet', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              'Upload PDF, DOCX, TXT, or Markdown electrical engineering books. The app will extract text and create an offline searchable index.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
