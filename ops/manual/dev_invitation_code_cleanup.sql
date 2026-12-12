-- DEV only. Verify the DEV connection, then pause and drain invitation, draw,
-- message and participation writes before taking a recoverable backup. Keep a
-- restricted snapshot of both invitations and the linked draw result.
--
-- Run before merging the canonical CHECK migration into develop:
-- psql -X -v ON_ERROR_STOP=1 -v VERBOSITY=terse -f <file>
-- With writes still paused, verify all codes satisfy the CHECK predicate and
-- compare the target rows and linked result with the snapshot. Only the two
-- code values should differ. Both used_draw_count values must match the
-- snapshot. The draw result count is a separate check. Keep codes private.
--
-- On failure, roll back or disconnect and verify state before retrying,
-- including when the commit result is unclear. To reverse a committed cleanup
-- before the CHECK is installed, keep writes paused, verify the post-cleanup
-- state, then restore the saved codes in one transaction: ID 7 first, ID 10
-- second. Once the CHECK is installed or writes resume, use a reviewed correction.

BEGIN ISOLATION LEVEL READ COMMITTED;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
SET LOCAL row_security = off;
SET LOCAL search_path = pg_catalog;

DO $$
DECLARE
    deleted_invite_id CONSTANT bigint := 7;
    active_invite_id CONSTANT bigint := 10;
    target_content_id CONSTANT bigint := 3;
    canonical_pattern CONSTANT text := '^[A-Z0-9_-]{1,100}$';
    deleted_code text;
    active_code text;
BEGIN
    SELECT code INTO deleted_code
    FROM public.invitation_codes
    WHERE id = deleted_invite_id
      AND content_id = target_content_id
      AND deleted_at IS NOT NULL
    FOR UPDATE;

    SELECT code INTO active_code
    FROM public.invitation_codes
    WHERE id = active_invite_id
      AND content_id = target_content_id
      AND deleted_at IS NULL
    FOR UPDATE;

    IF deleted_code IS NULL OR active_code IS NULL
        OR deleted_code COLLATE "C" = active_code
        OR upper(deleted_code COLLATE "C") <> active_code
        OR active_code COLLATE "C" !~ canonical_pattern
        OR deleted_code COLLATE "C" !~ '^[A-Za-z0-9_-]{1,100}$'
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: expected same-content case conflict is absent';
    END IF;

    -- The CHECK also covers soft-deleted invitations.
    IF EXISTS (
        SELECT 1 FROM public.invitation_codes
        WHERE id NOT IN (deleted_invite_id, active_invite_id)
          AND code COLLATE "C" !~ canonical_pattern
    )
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: another invitation code violates the canonical CHECK';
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

    -- Both target codes share this case-folded key within the target content.
    IF EXISTS (
        SELECT 1 FROM public.participation_histories
        WHERE content_id = target_content_id
          AND upper(invitation_code COLLATE "C") = active_code
    )
    THEN
        RAISE EXCEPTION 'DEV cleanup stopped: participation history refers to the target codes';
    END IF;

    UPDATE public.invitation_codes
    SET code = upper(gen_random_uuid()::text COLLATE "C")
    WHERE id = active_invite_id;

    UPDATE public.invitation_codes
    SET code = active_code
    WHERE id = deleted_invite_id;
END;
$$;

COMMIT;
