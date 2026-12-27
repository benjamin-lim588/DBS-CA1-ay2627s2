CREATE OR REPLACE FUNCTION public.create_comment(
    p_member_id INTEGER,
    p_review_id INTEGER,
    p_comment_text TEXT,
    p_parent_comment_id INTEGER DEFAULT NULL
)
RETURNS INTEGER AS
$$
DECLARE
    review_author_id INTEGER;
    parent_review_id INTEGER;
    parent_author_id INTEGER;
    new_comment_id INTEGER;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member ID % does not exist.', p_member_id;
    END IF;

    SELECT member_id INTO review_author_id
    FROM public.review
    WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review ID % does not exist.', p_review_id;
    END IF;

    IF p_comment_text IS NULL OR LENGTH(TRIM(p_comment_text)) = 0 THEN
        RAISE EXCEPTION 'Comment text cannot be NULL, empty or only spaces.';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        IF p_member_id = review_author_id THEN
            RAISE EXCEPTION 'You cannot post a top-level comment on your own review.';
        END IF;
    ELSE
        SELECT review_id, member_id INTO parent_review_id, parent_author_id
        FROM public.comment
        WHERE id = p_parent_comment_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Parent comment ID % does not exist.', p_parent_comment_id;
        ELSIF parent_review_id <> p_review_id THEN
            RAISE EXCEPTION 'Parent comment ID % belongs to a different review.', p_parent_comment_id;
        ELSIF p_member_id = review_author_id AND p_member_id = parent_author_id THEN
            RAISE EXCEPTION 'On your own review, you can only reply to comments by other members.';
        END IF;
    END IF;

    INSERT INTO public.comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, p_comment_text)
    RETURNING id INTO new_comment_id;

    RETURN new_comment_id;
END;
$$
LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.get_comments(p_review_id INTEGER)
RETURNS TABLE (
    id INTEGER,
    review_id INTEGER,
    member_id INTEGER,
    username VARCHAR(50),
    parent_comment_id INTEGER,
    comment_text TEXT,
    created_at TIMESTAMP
)
AS
$$
BEGIN
    RETURN QUERY
    SELECT c.id, c.review_id, c.member_id, m.username, c.parent_comment_id, c.comment_text, c.created_at
    FROM public.comment AS c
    JOIN public.member AS m ON m.id = c.member_id
    WHERE c.review_id = p_review_id
    ORDER BY c.created_at, c.id;
END;
$$
LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.delete_comment(p_member_id INTEGER, p_comment_id INTEGER)
RETURNS INTEGER AS
$$
DECLARE
    comment_author_id INTEGER;
BEGIN
    -- Lock the parent row so a concurrent reply cannot slip in before the DELETE.
    SELECT member_id INTO comment_author_id
    FROM public.comment
    WHERE id = p_comment_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment ID % does not exist.', p_comment_id;
    ELSIF p_member_id IS NULL OR p_member_id <> comment_author_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    -- Direct replies become roots. Deeper replies keep their immediate parents.
    UPDATE public.comment
    SET parent_comment_id = NULL
    WHERE parent_comment_id = p_comment_id;

    DELETE FROM public.comment
    WHERE id = p_comment_id AND member_id = p_member_id;

    RETURN p_comment_id;
END;
$$
LANGUAGE plpgsql;
