import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:xml/xml.dart';
import 'package:uuid/uuid.dart';
import '../../core/utils/chinese_sentence_splitter.dart';
import '../../data/models/chapter.dart';
import 'txt_parser.dart';

class EpubParser {
  static const _uuid = Uuid();

  Future<ParsedBook> parse(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    // 1. 找 container.xml → opf 路径
    final containerXml = _readText(archive, 'META-INF/container.xml');
    if (containerXml == null) throw Exception('无效的 EPUB 文件：缺少 container.xml');
    final opfPath = _extractOpfPath(containerXml);

    // 2. 解析 opf
    final opfContent = _readText(archive, opfPath);
    if (opfContent == null) throw Exception('无效的 EPUB 文件：缺少 OPF 文件');
    final opfDir = opfPath.contains('/')
        ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1)
        : '';
    final opfData = _parseOpf(opfContent, opfDir, archive);

    // 3. 提取封面图片
    final coverBytes = _extractCover(archive, opfData.coverHref);

    // 4. 按 spine 顺序提取章节
    final bookId = _uuid.v4();
    int globalOffset = 0;
    final chapters = <Chapter>[];

    for (int i = 0; i < opfData.spineItems.length; i++) {
      final item = opfData.spineItems[i];
      final htmlText = _readText(archive, item.href);
      if (htmlText == null) continue;
      final plainText = _htmlToPlainText(htmlText).trim();
      if (plainText.isEmpty) continue;

      final sentences = ChineseSentenceSplitter.split(plainText);
      chapters.add(Chapter(
        id: _uuid.v4(),
        bookId: bookId,
        index: chapters.length,
        title: item.title ?? '第 ${chapters.length + 1} 章',
        content: plainText,
        charOffset: globalOffset,
        sentences: sentences,
      ));
      globalOffset += plainText.length;
    }

    if (chapters.isEmpty) throw Exception('EPUB 解析失败：未找到任何章节内容');

    return ParsedBook(
      title: opfData.title.isNotEmpty ? opfData.title : '未知书名',
      author: opfData.author.isNotEmpty ? opfData.author : '未知作者',
      chapters: chapters,
      coverImageBytes: coverBytes,
    );
  }

  String? _readText(Archive archive, String path) {
    final file = archive.findFile(path);
    if (file == null) return null;
    return utf8.decode(file.content as List<int>, allowMalformed: true);
  }

  String _extractOpfPath(String containerXml) {
    final doc = XmlDocument.parse(containerXml);
    final rootFile = doc.findAllElements('rootfile').firstOrNull;
    return rootFile?.getAttribute('full-path') ?? 'OEBPS/content.opf';
  }

  _OpfData _parseOpf(String opfContent, String opfDir, Archive archive) {
    final doc = XmlDocument.parse(opfContent);

    // 元数据
    final title = doc.findAllElements('dc:title').firstOrNull?.innerText ?? '';
    final author =
        doc.findAllElements('dc:creator').firstOrNull?.innerText ?? '';

    // manifest: id → href + mediaType 映射
    final manifest = <String, _ManifestItem>{};
    for (final item in doc.findAllElements('item')) {
      final id = item.getAttribute('id') ?? '';
      final href = opfDir + (item.getAttribute('href') ?? '');
      final mediaType = item.getAttribute('media-type') ?? '';
      manifest[id] = _ManifestItem(id: id, href: href, mediaType: mediaType);
    }

    // spine: 确定章节顺序
    final spineItems = <_SpineItem>[];
    final ncxId = doc.findAllElements('spine').firstOrNull
            ?.getAttribute('toc') ??
        '';

    for (final itemRef in doc.findAllElements('itemref')) {
      final idRef = itemRef.getAttribute('idref') ?? '';
      final manifestItem = manifest[idRef];
      if (manifestItem == null) continue;
      if (!manifestItem.mediaType.contains('html')) continue;
      spineItems.add(_SpineItem(href: manifestItem.href));
    }

    // NCX 目录（章节标题）
    if (ncxId.isNotEmpty && manifest.containsKey(ncxId)) {
      final ncxText = _readText(archive, manifest[ncxId]!.href);
      if (ncxText != null) {
        _enrichTitlesFromNcx(ncxText, spineItems, opfDir);
      }
    }

    // 封面
    String? coverHref;
    final coverMeta = doc.findAllElements('meta').where(
        (e) => e.getAttribute('name') == 'cover').firstOrNull;
    if (coverMeta != null) {
      final coverId = coverMeta.getAttribute('content') ?? '';
      coverHref = manifest[coverId]?.href;
    }

    return _OpfData(
      title: title,
      author: author,
      spineItems: spineItems,
      coverHref: coverHref,
    );
  }

  void _enrichTitlesFromNcx(
      String ncxText, List<_SpineItem> spineItems, String opfDir) {
    try {
      final doc = XmlDocument.parse(ncxText);
      final navPoints = doc.findAllElements('navPoint').toList();
      for (final navPoint in navPoints) {
        final label =
            navPoint.findAllElements('text').firstOrNull?.innerText ?? '';
        final contentSrc =
            navPoint.findAllElements('content').firstOrNull?.getAttribute('src') ??
                '';
        // 去掉锚点 (#...)
        final srcPath =
            opfDir + contentSrc.split('#').first;
        for (final item in spineItems) {
          if (item.href == srcPath && item.title == null) {
            item.title = label.trim();
            break;
          }
        }
      }
    } catch (_) {
      // NCX 解析失败不影响主流程
    }
  }

  String _htmlToPlainText(String html) {
    final doc = html_parser.parse(html);
    doc.querySelectorAll('script, style, head').forEach((e) => e.remove());
    final body = doc.body;
    if (body == null) return '';
    final buffer = StringBuffer();
    _walkNode(body, buffer);
    return buffer.toString();
  }

  void _walkNode(dynamic node, StringBuffer buffer) {
    final nodeType = node.nodeType as int? ?? 0;
    if (nodeType == 3) {
      final text = (node.text as String?)?.trim() ?? '';
      if (text.isNotEmpty) buffer.write(text);
      return;
    }
    if (nodeType != 1) return; // 跳过注释节点、处理指令等非 Element 节点
    final tag = (node.localName as String?)?.toLowerCase() ?? '';
    const blockTags = {'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li'};
    if (tag == 'br') {
      buffer.write('\n');
    }
    if (blockTags.contains(tag) && buffer.isNotEmpty) {
      buffer.write('\n');
    }
    for (final child in node.nodes) {
      _walkNode(child, buffer);
    }
    if (blockTags.contains(tag)) {
      buffer.write('\n');
    }
  }

  List<int>? _extractCover(Archive archive, String? coverHref) {
    if (coverHref == null) return null;
    final file = archive.findFile(coverHref);
    if (file == null) return null;
    return file.content as List<int>;
  }
}

class _OpfData {
  final String title;
  final String author;
  final List<_SpineItem> spineItems;
  final String? coverHref;

  _OpfData({
    required this.title,
    required this.author,
    required this.spineItems,
    this.coverHref,
  });
}

class _ManifestItem {
  final String id;
  final String href;
  final String mediaType;

  _ManifestItem({required this.id, required this.href, required this.mediaType});
}

class _SpineItem {
  final String href;
  String? title;

  _SpineItem({required this.href, this.title});
}
