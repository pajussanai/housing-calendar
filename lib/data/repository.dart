// 정적 JSON v2 읽기. DB·API 키 없이 같은 사이트의 data/v1/ 아래 파일만 읽는다.
// 월 파일·상세 파일 모두 index.json에 적힌 경로를 쓴다(파일명을 만들지 않음).
// 받은 바이트의 SHA-256이 기대 해시와 다르면 쓰지 않는다.
// 경로는 페이지 주소 기준 상대 경로라 GitHub Pages 하위 경로(/housing-calendar/)에서도 같은 사이트 안을 읽는다.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

/// 파일 가져오기(웹: HTTP, 시험: 로컬 파일)
typedef Fetcher = Future<Uint8List> Function(String path);

class DataException implements Exception {
  final String message;
  const DataException(this.message);
  @override
  String toString() => message;
}

/// 해시가 이름에 없는 파일(index.json, status.json)은 갱신 즉시 반영되도록 브라우저·CDN 캐시를 우회한다.
/// 해시 이름 파일은 내용이 바뀌면 이름도 바뀌므로 캐시를 그대로 쓴다.
const _mutableFiles = {'index.json', 'status.json'};

Fetcher httpFetcher({String base = 'data/v1/'}) => (path) async {
  var uri = Uri.base.removeFragment().resolve('$base$path');
  if (_mutableFiles.contains(path)) {
    uri = uri.replace(
      queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'},
    );
  }
  final res = await http.get(uri);
  if (res.statusCode != 200) {
    throw DataException('파일을 불러오지 못했어요 (HTTP ${res.statusCode})');
  }
  return res.bodyBytes;
};

class CalendarRepository {
  final Fetcher fetch;
  CalendarRepository(this.fetch);

  CalendarIndex? _index;
  final _months = <String, MonthData>{};
  final _details = <String, AnnDetail>{};

  Future<CalendarIndex> index() async {
    if (_index != null) return _index!;
    final bytes = await fetch('index.json');
    final idx = CalendarIndex.fromJson(
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    );
    if (idx.schema != 2) {
      throw DataException('지원하지 않는 데이터 형식(schema ${idx.schema})');
    }
    return _index = idx;
  }

  /// 그 달의 일정. index에 없는 달은 null(일정 데이터 없음 — 임의로 만들지 않음)
  Future<MonthData?> month(String ym) async {
    if (_months.containsKey(ym)) return _months[ym];
    final ref = (await index()).months[ym];
    if (ref == null) return null;
    final bytes = await fetch(ref.file);
    _verify(bytes, ref.sha256, ref.file);
    return _months[ym] = MonthData.fromJson(
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    );
  }

  /// 공고 상세. 경로는 index.json details에서 찾고, 경로의 해시가 월 파일의 상세 SHA-256과 같아야 한다.
  /// 상세가 없는 공고(또는 details가 없는 이전 형식 index)는 null.
  Future<AnnDetail?> detail(AnnSummary a) async {
    if (a.detailSha == null) return null;
    final path = (await index()).details[a.key];
    if (path == null) return null;
    if (!path.endsWith('.${a.detailSha}.json')) {
      throw DataException('상세 경로와 해시가 맞지 않아요: $path');
    }
    if (_details.containsKey(path)) return _details[path];
    final bytes = await fetch(path);
    _verify(bytes, a.detailSha!, path);
    return _details[path] = AnnDetail.fromJson(
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
    );
  }

  /// 수집·생성 상태. 파일이 없거나 형식이 맞지 않으면 null(달력·상세에는 영향 없음).
  Future<DataStatus?> status() async {
    try {
      final bytes = await fetch('status.json');
      return DataStatus.fromJson(
        jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  final _lists = <String, List<ListEntry>>{};

  /// 공고 목록: 'active'(상세 보관) 또는 'history'(이력). index에 없으면 빈 목록. 해시 검증.
  Future<List<ListEntry>> list(String name) async {
    if (_lists.containsKey(name)) return _lists[name]!;
    final ref = (await index()).lists[name];
    if (ref == null) return _lists[name] = const [];
    final bytes = await fetch(ref.file);
    _verify(bytes, ref.sha256, ref.file);
    final rows = (jsonDecode(utf8.decode(bytes)) as Map)['rows'] as List;
    return _lists[name] = [
      for (final r in rows.cast<Map<String, dynamic>>())
        ListEntry.fromJson(r, history: name == 'history'),
    ];
  }

  /// 이력 공고 한 건(상세 파일이 정리된 공고). 없으면 null
  Future<ListEntry?> historyEntry(String key) async =>
      (await list('history')).where((e) => e.key == key).firstOrNull;

  /// 공고 목록에서 상세 보기용 요약(상세 SHA-256은 index details 경로에서 읽음)
  Future<AnnSummary> summaryOf(ListEntry e) async {
    final path = (await index()).details[e.key];
    final sha = path == null
        ? null
        : RegExp(r'\.([0-9a-f]{64})\.json$').firstMatch(path)?.group(1);
    return AnnSummary(
      e.key,
      e.title,
      e.source,
      e.region,
      e.supplyType,
      e.status,
      sha,
    );
  }

  void _verify(Uint8List bytes, String expected, String path) {
    final got = sha256.convert(bytes).toString();
    if (got != expected) throw DataException('데이터 검증 실패: $path');
  }
}
