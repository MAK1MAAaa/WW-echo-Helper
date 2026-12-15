final _fullWidthAscii = RegExp(r'[！-～]');
final _spaces = RegExp(r'[\s\u3000]+');
final _nameSeparators = RegExp(r'[·・･•∙:]+');

/// 统一截图、粘贴和手工搜索中的全角字符与间隔。
String compactEchoText(String value) => value
    .replaceAllMapped(
      _fullWidthAscii,
      (match) => String.fromCharCode(match[0]!.codeUnitAt(0) - 0xfee0),
    )
    .replaceAll(_spaces, '');

/// 只用于文本匹配，保留异相、梦魇等前缀，档案仍使用原名和图鉴 ID。
String echoNameKey(String value) =>
    compactEchoText(value).replaceAll(_nameSeparators, '').toLowerCase();
