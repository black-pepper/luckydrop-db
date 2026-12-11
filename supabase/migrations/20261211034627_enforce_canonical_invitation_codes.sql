ALTER TABLE public.invitation_codes
    ADD CONSTRAINT invitation_codes_code_canonical_check
    CHECK (code COLLATE "C" ~ '^[A-Z0-9_-]{1,100}$');
