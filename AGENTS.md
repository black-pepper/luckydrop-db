# Session Notes

이 저장소에서 새 세션을 시작하면 아래 내용을 먼저 확인하고 작업합니다.

## Environment

- 작업 환경은 GitHub Codespaces입니다.
- 저장소는 LuckyDrop의 Supabase 데이터베이스 스키마와 마이그레이션을 관리합니다.
- 모든 스키마 변경은 `supabase/migrations/`의 SQL 파일을 통해 관리합니다.

## Database Deployment

- 데이터베이스는 DEV DB와 PROD DB로 분리되어 있습니다.
- `develop` 브랜치에 push되면 GitHub Actions가 DEV DB에 배포합니다.
- `main` 브랜치에 push되면 GitHub Actions가 PROD DB에 배포합니다.

## 기타 참고 사항
- supabase의 Data API를 사용하지 않습니다. public 스키마는 오직 Spring 백엔드 서버에서만 접근합니다.
