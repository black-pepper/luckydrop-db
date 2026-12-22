BEGIN;

DO $$
DECLARE
    duplicate_key record;
    rename_pair record;
    has_legacy boolean;
    has_canonical boolean;
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.participation_histories
        WHERE length(invitation_code) > 100
    ) THEN
        RAISE EXCEPTION 'Cannot align participation_histories.invitation_code: values longer than 100 characters exist';
    END IF;

    SELECT user_id, content_id, invitation_code
    INTO duplicate_key
    FROM public.participation_histories
    GROUP BY user_id, content_id, invitation_code
    HAVING count(*) > 1
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'Cannot add participation_histories unique constraint: duplicate key exists for user_id %, content_id %, invitation_code %',
            duplicate_key.user_id,
            duplicate_key.content_id,
            duplicate_key.invitation_code;
    END IF;

    FOR rename_pair IN
        SELECT *
        FROM (
            VALUES
                ('draw_code_id_seq', 'invitation_codes_id_seq'),
                ('draw_result_id_seq', 'draw_results_id_seq'),
                ('participation_history_id_seq', 'participation_histories_id_seq'),
                ('reward_id_seq', 'rewards_id_seq')
        ) AS pairs(legacy_name, canonical_name)
    LOOP
        has_legacy := to_regclass(format('public.%I', rename_pair.legacy_name)) IS NOT NULL;
        has_canonical := to_regclass(format('public.%I', rename_pair.canonical_name)) IS NOT NULL;

        IF has_legacy AND has_canonical THEN
            RAISE EXCEPTION 'Cannot rename sequence %.% to %.%: both objects exist',
                'public',
                rename_pair.legacy_name,
                'public',
                rename_pair.canonical_name;
        END IF;
    END LOOP;

    FOR rename_pair IN
        SELECT *
        FROM (
            VALUES
                ('public.draw_results', 'draw_result_pkey', 'draw_results_pkey'),
                ('public.invitation_codes', 'draw_code_pkey', 'invitation_codes_pkey'),
                ('public.inquiries', 'inquiry_pkey', 'inquiries_pkey'),
                ('public.participation_histories', 'participation_history_pkey', 'participation_histories_pkey'),
                ('public.rewards', 'reward_pkey', 'rewards_pkey'),
                ('public.draw_results', 'draw_result_draw_code_id_fkey', 'draw_results_invitation_code_id_fkey'),
                ('public.draw_results', 'draw_result_reward_id_fkey', 'draw_results_reward_id_fkey'),
                ('public.inquiries', 'inquiry_user_id_fkey', 'inquiries_user_id_fkey'),
                ('public.participation_histories', 'participation_history_content_id_fkey', 'participation_histories_content_id_fkey'),
                ('public.participation_histories', 'participation_history_user_id_fkey', 'participation_histories_user_id_fkey')
        ) AS pairs(table_name, legacy_name, canonical_name)
    LOOP
        SELECT EXISTS (
            SELECT 1
            FROM pg_constraint
            WHERE conrelid = to_regclass(rename_pair.table_name)
              AND conname = rename_pair.legacy_name
        )
        INTO has_legacy;

        SELECT EXISTS (
            SELECT 1
            FROM pg_constraint
            WHERE conrelid = to_regclass(rename_pair.table_name)
              AND conname = rename_pair.canonical_name
        )
        INTO has_canonical;

        IF has_legacy AND has_canonical THEN
            RAISE EXCEPTION 'Cannot rename constraint %.% to %.%: both constraints exist',
                rename_pair.table_name,
                rename_pair.legacy_name,
                rename_pair.table_name,
                rename_pair.canonical_name;
        END IF;
    END LOOP;
END $$;

ALTER TABLE public.inquiries DISABLE ROW LEVEL SECURITY;

ALTER TABLE public.participation_histories
    DROP COLUMN IF EXISTS created_at;

ALTER TABLE public.participation_histories
    ALTER COLUMN invitation_code TYPE character varying(100);

ALTER TABLE public.participation_histories
    ALTER COLUMN id DROP IDENTITY IF EXISTS;

DO $$
DECLARE
    rename_pair record;
BEGIN
    FOR rename_pair IN
        SELECT *
        FROM (
            VALUES
                ('draw_code_id_seq', 'invitation_codes_id_seq'),
                ('draw_result_id_seq', 'draw_results_id_seq'),
                ('reward_id_seq', 'rewards_id_seq')
        ) AS pairs(legacy_name, canonical_name)
    LOOP
        IF to_regclass(format('public.%I', rename_pair.legacy_name)) IS NOT NULL
           AND to_regclass(format('public.%I', rename_pair.canonical_name)) IS NULL THEN
            EXECUTE format(
                'ALTER SEQUENCE public.%I RENAME TO %I',
                rename_pair.legacy_name,
                rename_pair.canonical_name
            );
        END IF;
    END LOOP;
END $$;

CREATE SEQUENCE IF NOT EXISTS public.participation_histories_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.draw_results_id_seq OWNED BY public.draw_results.id;
ALTER SEQUENCE public.invitation_codes_id_seq OWNED BY public.invitation_codes.id;
ALTER SEQUENCE public.participation_histories_id_seq OWNED BY public.participation_histories.id;
ALTER SEQUENCE public.rewards_id_seq OWNED BY public.rewards.id;

ALTER TABLE ONLY public.draw_results
    ALTER COLUMN id SET DEFAULT nextval('public.draw_results_id_seq'::regclass);

ALTER TABLE ONLY public.invitation_codes
    ALTER COLUMN id SET DEFAULT nextval('public.invitation_codes_id_seq'::regclass);

ALTER TABLE ONLY public.participation_histories
    ALTER COLUMN id SET DEFAULT nextval('public.participation_histories_id_seq'::regclass);

ALTER TABLE ONLY public.rewards
    ALTER COLUMN id SET DEFAULT nextval('public.rewards_id_seq'::regclass);

SELECT setval(
    'public.participation_histories_id_seq',
    GREATEST((SELECT COALESCE(max(id), 0) + 1 FROM public.participation_histories), 1),
    false
);

REVOKE ALL ON SEQUENCE public.draw_results_id_seq FROM anon, authenticated;
REVOKE ALL ON SEQUENCE public.invitation_codes_id_seq FROM anon, authenticated;
REVOKE ALL ON SEQUENCE public.participation_histories_id_seq FROM anon, authenticated;
REVOKE ALL ON SEQUENCE public.rewards_id_seq FROM anon, authenticated;

GRANT ALL ON SEQUENCE public.draw_results_id_seq TO service_role;
GRANT ALL ON SEQUENCE public.invitation_codes_id_seq TO service_role;
GRANT ALL ON SEQUENCE public.participation_histories_id_seq TO service_role;
GRANT ALL ON SEQUENCE public.rewards_id_seq TO service_role;

DO $$
DECLARE
    rename_pair record;
BEGIN
    FOR rename_pair IN
        SELECT *
        FROM (
            VALUES
                ('public.draw_results', 'draw_result_pkey', 'draw_results_pkey'),
                ('public.invitation_codes', 'draw_code_pkey', 'invitation_codes_pkey'),
                ('public.inquiries', 'inquiry_pkey', 'inquiries_pkey'),
                ('public.participation_histories', 'participation_history_pkey', 'participation_histories_pkey'),
                ('public.rewards', 'reward_pkey', 'rewards_pkey'),
                ('public.draw_results', 'draw_result_draw_code_id_fkey', 'draw_results_invitation_code_id_fkey'),
                ('public.draw_results', 'draw_result_reward_id_fkey', 'draw_results_reward_id_fkey'),
                ('public.inquiries', 'inquiry_user_id_fkey', 'inquiries_user_id_fkey'),
                ('public.participation_histories', 'participation_history_content_id_fkey', 'participation_histories_content_id_fkey'),
                ('public.participation_histories', 'participation_history_user_id_fkey', 'participation_histories_user_id_fkey')
        ) AS pairs(table_name, legacy_name, canonical_name)
    LOOP
        IF EXISTS (
            SELECT 1
            FROM pg_constraint
            WHERE conrelid = to_regclass(rename_pair.table_name)
              AND conname = rename_pair.legacy_name
        ) THEN
            EXECUTE format(
                'ALTER TABLE %s RENAME CONSTRAINT %I TO %I',
                rename_pair.table_name,
                rename_pair.legacy_name,
                rename_pair.canonical_name
            );
        END IF;
    END LOOP;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'public.participation_histories'::regclass
          AND conname = 'participation_histories_user_id_content_id_invitation_code_key'
    ) THEN
        ALTER TABLE ONLY public.participation_histories
            ADD CONSTRAINT participation_histories_user_id_content_id_invitation_code_key
            UNIQUE (user_id, content_id, invitation_code);
    END IF;
END $$;

COMMIT;
