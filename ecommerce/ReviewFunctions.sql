CREATE OR REPLACE FUNCTION public.create_review(
    p_member_id INTEGER,
    p_product_id INTEGER,
    p_rating INTEGER,
    p_review_text TEXT
)
RETURNS INTEGER AS
$$
DECLARE
    matching_items BIGINT;
    completed_items BIGINT;
    new_review_id INTEGER;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member ID % does not exist.', p_member_id;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product ID % does not exist.', p_product_id;
    END IF;

    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be an integer from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR TRIM(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be NULL, empty or only spaces.';
    END IF;

    -- COUNT(*) counts every matching item. The second COUNT skips NULLs:
    -- CASE returns 1 for a completed order and NULL for every other status.
    SELECT COUNT(*), COUNT(CASE WHEN so.status = 'COMPLETED' THEN 1 END)
    INTO matching_items, completed_items
    FROM public.sale_order AS so
    JOIN public.sale_order_item AS item ON item.sale_order_id = so.id
    WHERE so.member_id = p_member_id AND item.product_id = p_product_id;

    IF matching_items = 0 THEN
        RAISE EXCEPTION 'Member % has never ordered product %.', p_member_id, p_product_id;
    ELSIF completed_items = 0 THEN
        RAISE EXCEPTION 'Member % has no completed order for product %.', p_member_id, p_product_id;
    END IF;

    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, p_review_text)
    RETURNING id INTO new_review_id;

    RETURN new_review_id;
END;
$$
LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.get_reviews(p_member_id INTEGER)
RETURNS TABLE (
    id INTEGER,
    product_id INTEGER,
    product_name VARCHAR(255),
    rating INTEGER,
    review_text TEXT,
    created_at TIMESTAMP,
    updated_at TIMESTAMP
)
AS
$$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member AS m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member ID % does not exist.', p_member_id;
    END IF;

    RETURN QUERY
    SELECT r.id, r.product_id, p.name, r.rating, r.review_text, r.created_at, r.updated_at
    FROM public.review AS r
    JOIN public.product AS p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC, r.id DESC;
END;
$$
LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.update_review(
    p_member_id INTEGER,
    p_review_id INTEGER,
    p_rating INTEGER,
    p_review_text TEXT
)
RETURNS INTEGER AS
$$
BEGIN
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be an integer from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR TRIM(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be NULL, empty or only spaces.';
    END IF;

    UPDATE public.review
    SET rating = p_rating, review_text = p_review_text, updated_at = CURRENT_TIMESTAMP
    WHERE id = p_review_id AND member_id = p_member_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review ID % was not found for member %.', p_review_id, p_member_id;
    END IF;

    RETURN p_review_id;
END;
$$
LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.delete_review(p_member_id INTEGER, p_review_id INTEGER)
RETURNS INTEGER AS
$$
BEGIN
    -- The review_id foreign key cascades this deletion to the review's comments.
    DELETE FROM public.review
    WHERE id = p_review_id AND member_id = p_member_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review ID % was not found for member %.', p_review_id, p_member_id;
    END IF;

    RETURN p_review_id;
END;
$$
LANGUAGE plpgsql;
