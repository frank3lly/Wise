import 'package:drift/drift.dart';

import '../../features/library/domain/book_format.dart';
import '../../features/library/domain/reading_status.dart';
import '../../features/reading/domain/highlight.dart';
import '../../features/reading/domain/reader_preferences.dart';

/// Stores [ReadingStatus] as its stable wire value.
class ReadingStatusConverter extends TypeConverter<ReadingStatus, String> {
  const ReadingStatusConverter();

  @override
  ReadingStatus fromSql(String fromDb) => ReadingStatus.fromWire(fromDb);

  @override
  String toSql(ReadingStatus value) => value.wireValue;
}

/// Stores [BookFormat] as its stable wire value.
class BookFormatConverter extends TypeConverter<BookFormat, String> {
  const BookFormatConverter();

  @override
  BookFormat fromSql(String fromDb) {
    final format = BookFormat.fromWire(fromDb);
    if (format == null) {
      throw ArgumentError.value(fromDb, 'fromDb', 'Unknown book format');
    }
    return format;
  }

  @override
  String toSql(BookFormat value) => value.wireValue;
}

/// Stores [HighlightColor] as its stable wire value.
class HighlightColorConverter extends TypeConverter<HighlightColor, String> {
  const HighlightColorConverter();

  @override
  HighlightColor fromSql(String fromDb) => HighlightColor.fromWire(fromDb);

  @override
  String toSql(HighlightColor value) => value.wireValue;
}


/// Stores [ReaderMargin] as its stable wire value.
class ReaderMarginConverter extends TypeConverter<ReaderMargin, String> {
  const ReaderMarginConverter();

  @override
  ReaderMargin fromSql(String fromDb) => ReaderMargin.fromWire(fromDb);

  @override
  String toSql(ReaderMargin value) => value.wireValue;
}

/// Stores [ReaderTheme] as its stable wire value.
class ReaderThemeConverter extends TypeConverter<ReaderTheme, String> {
  const ReaderThemeConverter();

  @override
  ReaderTheme fromSql(String fromDb) => ReaderTheme.fromWire(fromDb);

  @override
  String toSql(ReaderTheme value) => value.wireValue;
}
