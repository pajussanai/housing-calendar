# 청약지키미 (Chungyak_Jikimmy)

청약홈·LH·마이홈·SH(서울주거포털)에 공개된 청약·공공주택 모집 일정을 달력으로 보여 주는 웹앱입니다.

- 주소: https://pajussanai.github.io/housing-calendar/
- 데이터: `web/data/v1/` 정적 JSON(공개 공고 정보). 앱은 서버·DB·API 키 없이 이 파일만 읽습니다.
- 모든 데이터 파일은 SHA-256으로 확인하며, 일정은 반드시 원문 공고에서 다시 확인하세요.
- 화면: 월간 달력 + 통합 공고 목록(일정 미정 공고 포함). 두 화면은 같은 공고 데이터를 씁니다.
- 공고 보존: 진행 중·예정·일정 미정·모집 종료 3개월 이내 공고는 상세 보관하고, 모집 종료 후 3개월이 지난 공고는 주요 정보만 이력으로 남깁니다(`tool/src/lifecycle.dart`).

## 개발

```
flutter pub get
dart run tool/verify_data.dart          # 데이터 경로·해시·목록·내부 필드 검사
dart run tool/publish_data.dart --src <원본 data/v1>   # 공개 데이터 갱신
flutter run -d chrome
flutter build web --release --base-href /housing-calendar/
```

`main` 브랜치에 push하면 GitHub Actions가 검사·빌드 후 GitHub Pages에 배포합니다.
