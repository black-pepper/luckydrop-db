BEGIN;

ALTER TABLE public.contents
  DROP CONSTRAINT contents_type_check;

UPDATE public.contents
SET type = 'MESSAGE'
WHERE type = 'MESSAGEBOX';

ALTER TABLE public.contents
  ADD CONSTRAINT contents_type_check CHECK (type IN ('DRAW', 'QUIZ', 'MESSAGE'));

COMMIT;
