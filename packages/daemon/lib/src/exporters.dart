import 'dart:convert';
import 'dart:typed_data';

import 'package:athena_agent_host/athena_agent_host.dart';
import 'package:athena_core/athena_core.dart';

import 'zip_writer.dart';

/// 幻灯片页。
class SlideSpec {
  const SlideSpec({required this.title, required this.bullets, this.notes});

  final String title;
  final List<String> bullets;
  final String? notes;
}

/// 解析 `slides` 制品内容 `{slides: [{title, bullets, notes?}]}`。
List<SlideSpec> parseSlides(JsonMap content) {
  final raw = content['slides'];
  if (raw is! List || raw.isEmpty) {
    throw const HostException(
      PortErrorCode.invalidParams,
      '幻灯片内容需要非空的 slides 数组',
    );
  }
  final slides = <SlideSpec>[];
  for (final item in raw) {
    if (item is! Map) {
      throw const HostException(PortErrorCode.invalidParams, '幻灯片条目格式错误');
    }
    final map = item.cast<String, Object?>();
    final title = map['title'];
    final bullets = map['bullets'];
    slides.add(
      SlideSpec(
        title: title is String ? title : '',
        bullets: bullets is List ? [for (final b in bullets) '$b'] : const [],
        notes: map['notes'] is String ? map['notes'] as String : null,
      ),
    );
  }
  return slides;
}

String _xml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _html(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// 生成最小可用的 PPTX（Open XML）。
Uint8List buildPptx(String title, List<SlideSpec> slides) {
  final files = <String, List<int>>{};
  void xml(String path, String text) => files[path] = utf8.encode(text);

  final slideOverrides = StringBuffer();
  final presentationRelationships = StringBuffer();
  final slideIds = StringBuffer();
  presentationRelationships.writeln(
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" '
    'Target="slideMasters/slideMaster1.xml"/>',
  );
  for (var index = 0; index < slides.length; index++) {
    final id = index + 1;
    final relId = id + 1;
    slideOverrides.writeln(
      '<Override PartName="/ppt/slides/slide$id.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
    );
    presentationRelationships.writeln(
      '<Relationship Id="rId$relId" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" '
      'Target="slides/slide$id.xml"/>',
    );
    slideIds.writeln('<p:sldId id="${255 + id}" r:id="rId$relId"/>');
    xml('ppt/slides/slide$id.xml', _slideXml(slides[index]));
    xml('ppt/slides/_rels/slide$id.xml.rels', _slideRelsXml);
  }
  final nextRel = slides.length + 2;
  presentationRelationships
    ..writeln(
      '<Relationship Id="rId$nextRel" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/presProps" '
      'Target="presProps.xml"/>',
    )
    ..writeln(
      '<Relationship Id="rId${nextRel + 1}" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/viewProps" '
      'Target="viewProps.xml"/>',
    )
    ..writeln(
      '<Relationship Id="rId${nextRel + 2}" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/tableStyles" '
      'Target="tableStyles.xml"/>',
    );

  xml(
    '[Content_Types].xml',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
<Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>
<Override PartName="/ppt/viewProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.viewProps+xml"/>
<Override PartName="/ppt/tableStyles.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.tableStyles+xml"/>
$slideOverrides</Types>''',
  );
  xml('_rels/.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
</Relationships>''');
  xml(
    'ppt/presentation.xml',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
<p:sldIdLst>
$slideIds</p:sldIdLst>
<p:sldSz cx="12192000" cy="6858000"/>
<p:notesSz cx="6858000" cy="9144000"/>
</p:presentation>''',
  );
  xml(
    'ppt/_rels/presentation.xml.rels',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
$presentationRelationships</Relationships>''',
  );
  xml('ppt/slideMasters/slideMaster1.xml', _slideMasterXml);
  xml(
    'ppt/slideMasters/_rels/slideMaster1.xml.rels',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
</Relationships>''',
  );
  xml('ppt/slideLayouts/slideLayout1.xml', _slideLayoutXml);
  xml(
    'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
</Relationships>''',
  );
  xml('ppt/theme/theme1.xml', _themeXml);
  xml(
    'ppt/presProps.xml',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentationPr xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"/>''',
  );
  xml(
    'ppt/viewProps.xml',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:viewPr xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:normalViewPr><p:restoredLeft sz="15620"/><p:restoredTop sz="94660"/></p:normalViewPr>
<p:slideViewPr><p:cSldViewPr snapToGrid="0"/></p:slideViewPr>
<p:gridSpacing cx="76200" cy="76200"/>
</p:viewPr>''',
  );
  xml(
    'ppt/tableStyles.xml',
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:tblStyleLst xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>''',
  );
  return buildZip(files);
}

const _slideRelXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" '
    'Target="../slideLayouts/slideLayout1.xml"/></Relationships>';
const _slideRelsXml = _slideRelXml;

String _slideXml(SlideSpec slide) {
  final title = _xml(slide.title);
  final bullets = StringBuffer();
  for (final bullet in slide.bullets) {
    bullets.write(
      '<a:p><a:pPr marL="342900" indent="-342900"><a:buChar char="•"/></a:pPr>'
      '<a:r><a:rPr lang="zh-CN" sz="2400"/><a:t>${_xml(bullet)}</a:t></a:r></a:p>',
    );
  }
  final notes = slide.notes == null || slide.notes!.trim().isEmpty
      ? ''
      : '<a:p><a:pPr marL="0" indent="0"/><a:r><a:rPr lang="zh-CN" sz="1400"/>'
            '<a:t>${_xml(slide.notes!.trim())}</a:t></a:r></a:p>';
  return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:spTree>
<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
<p:sp>
<p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>
<p:spPr><a:xfrm><a:off x="609600" y="457200"/><a:ext cx="10972800" cy="1371600"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>
<p:txBody><a:bodyPr wrap="square"/><a:lstStyle/><a:p><a:r><a:rPr lang="zh-CN" sz="4000" b="1"/><a:t>$title</a:t></a:r></a:p></p:txBody>
</p:sp>
<p:sp>
<p:nvSpPr><p:cNvPr id="3" name="Body"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>
<p:spPr><a:xfrm><a:off x="609600" y="1828800"/><a:ext cx="10972800" cy="4381500"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>
<p:txBody><a:bodyPr wrap="square"/><a:lstStyle/>$bullets$notes</p:txBody>
</p:sp>
</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sld>''';
}

const _slideMasterXml =
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:bg><p:bgPr><a:solidFill><a:schemeClr val="bg1"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>
<p:spTree>
<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
</p:spTree></p:cSld>
<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
<p:txStyles>
<p:titleStyle><a:lvl1pPr algn="l"><a:defRPr sz="4000"/></a:lvl1pPr></p:titleStyle>
<p:bodyStyle><a:lvl1pPr marL="0" indent="0"><a:defRPr sz="2400"/></a:lvl1pPr></p:bodyStyle>
<p:otherStyle><a:lvl1pPr><a:defRPr sz="1800"/></a:lvl1pPr></p:otherStyle>
</p:txStyles>
</p:sldMaster>''';

const _slideLayoutXml =
    '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank" preserve="1">
<p:cSld name="Blank"><p:spTree>
<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sldLayout>''';

const _themeXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Athena">
<a:themeElements>
<a:clrScheme name="Athena">
<a:dk1><a:srgbClr val="1F2328"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>
<a:dk2><a:srgbClr val="2F363D"/></a:dk2><a:lt2><a:srgbClr val="F6F8FA"/></a:lt2>
<a:accent1><a:srgbClr val="0969DA"/></a:accent1><a:accent2><a:srgbClr val="1A7F37"/></a:accent2>
<a:accent3><a:srgbClr val="BF8700"/></a:accent3><a:accent4><a:srgbClr val="CF222E"/></a:accent4>
<a:accent5><a:srgbClr val="8250DF"/></a:accent5><a:accent6><a:srgbClr val="1B7C83"/></a:accent6>
<a:hlink><a:srgbClr val="0969DA"/></a:hlink><a:folHlink><a:srgbClr val="8250DF"/></a:folHlink>
</a:clrScheme>
<a:fontScheme name="Athena">
<a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>
<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>
</a:fontScheme>
<a:fmtScheme name="Athena">
<a:fillStyleLst>
<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
</a:fillStyleLst>
<a:lnStyleLst>
<a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>
<a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>
<a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>
</a:lnStyleLst>
<a:effectStyleLst>
<a:effectStyle><a:effectLst/></a:effectStyle>
<a:effectStyle><a:effectLst/></a:effectStyle>
<a:effectStyle><a:effectLst/></a:effectStyle>
</a:effectStyleLst>
<a:bgFillStyleLst>
<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>
</a:bgFillStyleLst>
</a:fmtScheme>
</a:themeElements>
</a:theme>''';

/// 生成最小可用的 DOCX（把 Markdown 粗转为标题/列表/段落）。
Uint8List buildDocx(String title, String markdown) {
  final paragraphs = StringBuffer();
  for (final raw in const LineSplitter().convert(markdown)) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      paragraphs.write('<w:p/>');
      continue;
    }
    if (line.startsWith('## ')) {
      paragraphs.write(
        '<w:p><w:r><w:rPr><w:b/><w:sz w:val="28"/></w:rPr>'
        '<w:t xml:space="preserve">${_xml(line.substring(3))}</w:t></w:r></w:p>',
      );
    } else if (line.startsWith('# ')) {
      paragraphs.write(
        '<w:p><w:r><w:rPr><w:b/><w:sz w:val="36"/></w:rPr>'
        '<w:t xml:space="preserve">${_xml(line.substring(2))}</w:t></w:r></w:p>',
      );
    } else if (line.startsWith('- ') || line.startsWith('* ')) {
      paragraphs.write(
        '<w:p><w:r><w:t xml:space="preserve">• ${_xml(line.substring(2))}'
        '</w:t></w:r></w:p>',
      );
    } else {
      paragraphs.write(
        '<w:p><w:r><w:t xml:space="preserve">${_xml(line)}</w:t></w:r></w:p>',
      );
    }
  }
  final document =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:body>
$paragraphs
<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/></w:sectPr>
</w:body></w:document>''';
  return buildZip({
    '[Content_Types].xml': utf8.encode(
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''',
    ),
    '_rels/.rels': utf8.encode(
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''',
    ),
    'word/document.xml': utf8.encode(document),
  });
}

/// 把制品渲染成可发布的独立 HTML 文档。
String renderArtifactHtml(Artifact artifact, ArtifactVersion version) {
  switch (artifact.kind) {
    case ArtifactKind.web:
      final html = version.content['html'];
      if (html is String && html.trim().isNotEmpty) return html;
      return _htmlShell(artifact.title, '<p>（空网页）</p>');
    case ArtifactKind.document:
      final markdown = version.content['markdown'];
      return _htmlShell(artifact.title, _markdownToHtml('$markdown'));
    case ArtifactKind.slides:
      final slides = parseSlides(version.content);
      final body = StringBuffer();
      for (final slide in slides) {
        body.write('<section class="slide"><h1>${_html(slide.title)}</h1>');
        if (slide.bullets.isNotEmpty) {
          body.write('<ul>');
          for (final bullet in slide.bullets) {
            body.write('<li>${_html(bullet)}</li>');
          }
          body.write('</ul>');
        }
        if (slide.notes != null && slide.notes!.trim().isNotEmpty) {
          body.write('<p class="notes">${_html(slide.notes!.trim())}</p>');
        }
        body.write('</section>');
      }
      return _htmlShell(artifact.title, body.toString());
    case ArtifactKind.canvas:
      final svg = version.content['svg'];
      final body = svg is String && svg.trim().isNotEmpty
          ? '<div class="canvas">$svg</div>'
          : '<p>（空画布）</p>';
      return _htmlShell(artifact.title, body);
  }
}

String _htmlShell(String title, String body) =>
    '''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>${_html(title)}</title>
<style>
body{margin:0;padding:32px;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"PingFang SC","Microsoft YaHei",sans-serif;line-height:1.6;color:#1f2328;background:#fff;}
main{max-width:880px;margin:0 auto;}
h1{font-size:2em;margin:0 0 .6em;}h2{font-size:1.4em;margin:1.2em 0 .4em;}
ul{padding-left:1.4em}.slide{border-bottom:1px solid #d0d7de;padding:32px 0;}
.slide:last-child{border-bottom:none}.notes{color:#57606a;font-size:.9em}.canvas svg{max-width:100%;height:auto;}
code{background:#f6f8fa;padding:2px 4px;border-radius:4px;}
</style>
</head>
<body><main>$body</main></body>
</html>''';

String _markdownToHtml(String markdown) {
  final output = StringBuffer();
  var inList = false;
  void closeList() {
    if (inList) {
      output.write('</ul>');
      inList = false;
    }
  }

  for (final line in const LineSplitter().convert(markdown)) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      closeList();
      continue;
    }
    if (trimmed.startsWith('## ')) {
      closeList();
      output.write('<h2>${_html(trimmed.substring(3))}</h2>');
    } else if (trimmed.startsWith('# ')) {
      closeList();
      output.write('<h1>${_html(trimmed.substring(2))}</h1>');
    } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      if (!inList) {
        output.write('<ul>');
        inList = true;
      }
      output.write('<li>${_html(trimmed.substring(2))}</li>');
    } else {
      closeList();
      output.write('<p>${_html(trimmed)}</p>');
    }
  }
  closeList();
  return output.toString();
}
