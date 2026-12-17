
-- Add covering indexes for the two foreign keys identified by Supabase's database linter.
CREATE INDEX IF NOT EXISTS moderation_actions_issued_by_idx
  ON public.moderation_actions (issued_by);

CREATE INDEX IF NOT EXISTS moderation_appeals_appellant_id_idx
  ON public.moderation_appeals (appellant_id);

-- Harden SECURITY DEFINER trigger functions against search_path shadowing.
CREATE OR REPLACE FUNCTION public.bump_comment_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.posts
       SET comment_count = comment_count + 1
     WHERE id = NEW.post_id;
    RETURN NEW;
  ELSE
    UPDATE public.posts
       SET comment_count = greatest(0, comment_count - 1)
     WHERE id = OLD.post_id;
    RETURN OLD;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.bump_post_like_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE public.posts
       SET like_count = like_count + 1
     WHERE id = NEW.post_id;
    RETURN NEW;
  ELSE
    UPDATE public.posts
       SET like_count = greatest(0, like_count - 1)
     WHERE id = OLD.post_id;
    RETURN OLD;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.touch_conversation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  UPDATE public.conversations
     SET updated_at = pg_catalog.now()
   WHERE id = NEW.conversation_id;
  RETURN NEW;
END;
$function$;
