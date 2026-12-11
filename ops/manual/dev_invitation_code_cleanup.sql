-- DEV only. Run manually before merging the canonical CHECK migration into
-- develop, which triggers deployment. Rehearse against a synthetic staging
-- copy first. The operator must verify the DEV project ref, connection
-- endpoint, database and role against the approved DEV connection details.
-- Pause and drain invite writes, draws, messages and participation flows.
--
-- While writers are paused, confirm a recoverable backup and retain the two
-- invite rows and linked result in restricted storage for verification and
-- recovery. Keep code values out of logs, Git and shared communications.
-- Run the whole file in one session (psql -X -v ON_ERROR_STOP=1 -f <file>).
-- On error, roll back or disconnect. Recheck the snapshot before retrying.
-- If the commit outcome is unclear, compare against the protected backup
-- and verify current state before any retry. A committed cleanup fails a rerun.
--
-- After cleanup, verify the two rows and linked result against the backup
-- before releasing the migration. If reversal is required before the CHECK
-- is installed, keep writers stopped and verify both current rows and their
-- dependencies still match the post-cleanup state. With the same locks, in
-- one transaction restore the deleted row's saved code first, then the active
-- row's saved code. After the CHECK is installed or flows have resumed,
-- recover forward with a separately reviewed correction.

BEGIN ISOLATION LEVEL READ COMMITTED;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
SET LOCAL row_security = off;
SET LOCAL search_path = pg_catalog;

LOCK TABLE public.invitation_codes, public.draw_results, public.messages,
    public.participation_histories IN SHARE ROW EXCLUSIVE MODE;

DO $$
DECLARE
    deleted_invite_id CONSTANT bigint := 7;
    active_invite_id CONSTANT bigint := 10;
    target_content_id CONSTANT bigint := 3;
    canonical_pattern CONSTANT text := '^[A-Z0-9_-]{1,100}$';
    deleted_code text;
    active_code text;
    replacement_code text;
BEGIN
    SELECT code INTO deleted_code
    FROM public.invitation_codes
    WHERE id = deleted_invite_id
      AND content_id = target_content_id
      AND deleted_at IS NOT NULL;

    SELECT code INTO active_code
    FROM public.invitation_codes
    WHERE id = active_invite_id
      AND content_id = target_content_id
      AND deleted_at IS NULL;

    IF deleted_code IS NULL OR active_code IS NULL
        OR deleted_code COLLATE "C" = active_code
        OR upper(deleted_code COLLATE "C") <> active_code
        OR active_code COLLATE "C" !~ canonical_pattern
        OR deleted_code COLLATE "C" !~ '^[A-Za-z0-9_-]{1,100}$'
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: expected same-content case conflict is absent';
    END IF;

    -- These checks include soft-deleted invites. No stripping is needed for
    -- this snapshot: one row changes case and all other codes are canonical.
    IF (SELECT count(*) FROM public.invitation_codes) <> 27
        OR (SELECT count(*) FROM public.invitation_codes WHERE deleted_at IS NOT NULL) <> 1
        OR EXISTS (
            SELECT 1 FROM public.invitation_codes
            WHERE id <> deleted_invite_id AND code COLLATE "C" !~ canonical_pattern
        )
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: invitation snapshot has changed';
    END IF;

    IF (SELECT count(*) FROM public.draw_results WHERE invitation_code_id = active_invite_id) <> 1
        OR EXISTS (
            SELECT 1 FROM public.draw_results
            WHERE invitation_code_id = deleted_invite_id
               OR (invitation_code_id = active_invite_id AND content_id <> target_content_id)
        )
        OR EXISTS (
            SELECT 1 FROM public.messages
            WHERE invitation_code_id IN (deleted_invite_id, active_invite_id)
        )
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: draw result or message dependencies have changed';
    END IF;

    -- Histories store code text scoped by content. Check every history for
    -- an exact match outside the affected pair and a unique case-folded match.
    IF (SELECT count(*) FROM public.participation_histories) <> 2
        OR EXISTS (
            SELECT 1
            FROM public.participation_histories AS history
            WHERE NOT EXISTS (
                SELECT 1 FROM public.invitation_codes AS invite
                WHERE invite.content_id = history.content_id
                  AND invite.code COLLATE "C" = history.invitation_code
                  AND invite.id NOT IN (deleted_invite_id, active_invite_id)
            )
            OR (
                SELECT count(*) FROM public.invitation_codes AS invite
                WHERE invite.content_id = history.content_id
                  AND upper(invite.code COLLATE "C") = upper(history.invitation_code COLLATE "C")
            ) <> 1
        )
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: participation history snapshot has changed';
    END IF;

    LOOP
        replacement_code := upper(gen_random_uuid()::text COLLATE "C");
        EXIT WHEN NOT EXISTS (
            SELECT 1 FROM public.invitation_codes WHERE code COLLATE "C" = replacement_code
        );
    END LOOP;

    UPDATE public.invitation_codes
    SET code = replacement_code
    WHERE id = active_invite_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'DEV cleanup stopped: active invite update did not apply';
    END IF;

    UPDATE public.invitation_codes
    SET code = active_code
    WHERE id = deleted_invite_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'DEV cleanup stopped: deleted invite update did not apply';
    END IF;
END;
$$;

COMMIT;
