# luckydrop-db

LuckyDrop의 Supabase 데이터베이스 스키마와 마이그레이션을 관리하는 저장소입니다.

## 요구 사항

- Node.js 24 이상
- Docker
- 대상 Supabase 프로젝트 접근 권한

## 로컬 설정

의존성을 설치합니다.

```bash
npm ci
```

로컬 DB를 시작합니다.

```bash
npm run db:start
```

전체 로컬 Supabase 스택이 필요하면 아래 명령을 사용합니다.

```bash
npm run db:start:full
```

마이그레이션과 seed 데이터를 기준으로 로컬 데이터베이스를 초기화합니다.

```bash
npm run db:reset
```

기간 제약 회귀 검사를 실행합니다. 테스트 데이터는 트랜잭션으로 롤백됩니다.

```bash
npm run db:test
```

로컬 스택을 중지합니다.

```bash
npm run db:stop
```

로컬 데이터까지 삭제하며 중지합니다.

```bash
npm run db:stop:clean
```

Docker 사용량을 확인하거나 Supabase Docker 리소스를 정리합니다.

```bash
npm run db:space
npm run db:clean:docker
```

제한된 환경에서 CLI가 홈 디렉터리 아래에 캐시 디렉터리를 만들 수 없다면 명령 앞에 `HOME=/tmp`를 붙여 실행합니다.

## 마이그레이션

새 마이그레이션을 생성합니다.

```bash
npm run db:new -- migration_name
```

`supabase/migrations/`에 생성된 SQL 파일을 수정한 뒤, 데이터베이스가 처음부터 다시 만들어지는지 검증합니다.

```bash
npm run db:reset
```

로컬 Supabase Studio에서 스키마를 변경했다면 커밋하기 전에 변경 사항을 마이그레이션으로 추출합니다.

```bash
npm run db:diff -- migration_name
```

## 원격 배포

저장소를 원격 Supabase 프로젝트와 연결합니다.

```bash
npx supabase login
npx supabase link --project-ref <project-ref>
```

아직 반영되지 않은 마이그레이션을 원격 DB에 적용합니다.

```bash
npm run db:push
```

GitHub Actions는 브랜치별로 다른 Supabase 프로젝트에 마이그레이션을 배포합니다.

- `develop` 브랜치에 merge되면 `development` GitHub Environment의 secret으로 DEV DB에 배포합니다.
- `main` 브랜치에 merge되면 `production` GitHub Environment의 secret으로 PROD DB에 배포합니다.

배포를 사용하기 전에 GitHub Environments `development`, `production`을 만들고, 각 Environment에 아래 secrets를 설정해야 합니다.

- `SUPABASE_ACCESS_TOKEN`
- `SUPABASE_PROJECT_REF`
- `SUPABASE_DB_PASSWORD`

## 팀 규칙

- 모든 스키마 변경은 `supabase/migrations/`의 SQL 파일을 통해 관리합니다.
- Supabase Dashboard에서 원격 데이터베이스 스키마를 직접 변경하지 않습니다.
- PR을 열기 전에 `npm run db:reset`을 실행합니다.
- 운영 배포는 동시에 여러 migration push가 일어나지 않도록 조율합니다.
