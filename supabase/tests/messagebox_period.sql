-- Run against the local reset database with supabase db query --local --file.
DO $$
DECLARE
  owner_id bigint;
  box_id bigint;
  invitation_id bigint;
  start_time timestamptz := '2030-01-01 00:00:00+00';
  end_time timestamptz := '2030-01-02 00:00:00+00';
  period record;
  field_name text;
  rejected boolean;
  code_number integer := 0;
BEGIN
  BEGIN
  INSERT INTO public.users DEFAULT VALUES RETURNING id INTO owner_id;
  FOR period IN SELECT * FROM (VALUES
    (NULL::timestamptz, NULL::timestamptz),
    (start_time, NULL::timestamptz),
    (NULL::timestamptz, end_time),
    (start_time, end_time)
  ) AS periods(starts, ends)
  LOOP
    code_number := code_number + 1;
    INSERT INTO public.contents (user_id, type, title, code, description, start_at, end_at)
    VALUES (owner_id, 'MESSAGEBOX', 'period test', 'period-' || owner_id || '-' || code_number, 'question', period.starts, period.ends)
    RETURNING id INTO box_id;
  END LOOP;
  FOR period IN SELECT * FROM (VALUES (start_time, start_time), (end_time, start_time)) AS periods(starts, ends)
  LOOP
    rejected := false;
    BEGIN
      INSERT INTO public.contents (user_id, type, title, code, description, start_at, end_at)
      VALUES (owner_id, 'MESSAGEBOX', 'invalid period', 'invalid-' || owner_id, 'question', period.starts, period.ends);
    EXCEPTION WHEN check_violation THEN rejected := true;
    END;
    IF NOT rejected THEN RAISE EXCEPTION 'Invalid INSERT period accepted'; END IF;
    rejected := false;
    BEGIN
      UPDATE public.contents SET start_at = period.starts, end_at = period.ends WHERE id = box_id;
    EXCEPTION WHEN check_violation THEN rejected := true;
    END;
    IF NOT rejected THEN RAISE EXCEPTION 'Invalid UPDATE period accepted'; END IF;
  END LOOP;
  INSERT INTO public.contents (type, title, start_at, end_at) VALUES
    ('DRAW', 'legacy null', NULL, NULL), ('QUIZ', 'legacy null', NULL, NULL),
    ('DRAW', 'legacy equal', start_time, start_time), ('QUIZ', 'legacy equal', start_time, start_time);
  FOREACH field_name IN ARRAY ARRAY['user_id', 'code', 'description'] LOOP
    rejected := false;
    BEGIN
      INSERT INTO public.contents (user_id, type, title, code, description)
      VALUES (CASE WHEN field_name = 'user_id' THEN NULL ELSE owner_id END, 'MESSAGEBOX', 'required test',
        CASE WHEN field_name = 'code' THEN NULL ELSE 'required-' || owner_id || '-' || field_name END,
        CASE WHEN field_name = 'description' THEN NULL ELSE 'question' END);
    EXCEPTION WHEN check_violation THEN rejected := true;
    END;
    IF NOT rejected THEN RAISE EXCEPTION 'Missing % accepted', field_name; END IF;
  END LOOP;
  INSERT INTO public.contents (user_id, type, title, code, description)
    VALUES (owner_id, 'MESSAGEBOX', 'indefinite', 'indefinite-' || owner_id, 'question') RETURNING id INTO box_id;
  INSERT INTO public.invitation_codes (content_id, code, name, allowed_draw_count)
    VALUES (box_id, 'period-test', 'participant', 1) RETURNING id INTO invitation_id;
  INSERT INTO public.messages (content_id, invitation_code_id, body)
    VALUES (box_id, invitation_id, 'message');
  RAISE SQLSTATE 'P0002';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN NULL;
  END;
END $$;
