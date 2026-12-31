--
-- PostgreSQL database dump
--

\restrict 2gvc6dF1VeZQxQfsw6wxgshOveESlrBOOUNmz7EueKsRrXkV6ASMFIeIt7gdZsu

-- Dumped from database version 18.4
-- Dumped by pg_dump version 18.4

-- Started on 2026-12-31 12:26:16

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 240 (class 1255 OID 247078)
-- Name: create_comment(integer, integer, text, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_comment(p_member_id integer, p_review_id integer, p_comment_text text, p_parent_comment_id integer DEFAULT NULL::integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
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
$$;


--
-- TOC entry 249 (class 1255 OID 246916)
-- Name: create_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_review(p_member_id integer, p_product_id integer, p_rating integer, p_review_text text) RETURNS integer
    LANGUAGE plpgsql
    AS $$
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
$$;


--
-- TOC entry 251 (class 1255 OID 247080)
-- Name: delete_comment(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_comment(p_member_id integer, p_comment_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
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
$$;


--
-- TOC entry 235 (class 1255 OID 246922)
-- Name: delete_review(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_review(p_member_id integer, p_review_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
BEGIN
    -- The review_id foreign key cascades this deletion to the review's comments.
    DELETE FROM public.review
    WHERE id = p_review_id AND member_id = p_member_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review ID % was not found for member %.', p_review_id, p_member_id;
    END IF;

    RETURN p_review_id;
END;
$$;


--
-- TOC entry 250 (class 1255 OID 247079)
-- Name: get_comments(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_comments(p_review_id integer) RETURNS TABLE(id integer, review_id integer, member_id integer, username character varying, parent_comment_id integer, comment_text text, created_at timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
    RETURN QUERY
    SELECT c.id, c.review_id, c.member_id, m.username, c.parent_comment_id, c.comment_text, c.created_at
    FROM public.comment AS c
    JOIN public.member AS m ON m.id = c.member_id
    WHERE c.review_id = p_review_id
    ORDER BY c.created_at, c.id;
END;
$$;


--
-- TOC entry 233 (class 1255 OID 246920)
-- Name: get_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviews(p_member_id integer) RETURNS TABLE(id integer, product_id integer, product_name character varying, rating integer, review_text text, created_at timestamp without time zone, updated_at timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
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
$$;


--
-- TOC entry 252 (class 1255 OID 247252)
-- Name: get_sale_order_details(date, date, character varying, character, character varying, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_details(p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_product_type character varying DEFAULT NULL::character varying, p_gender character DEFAULT NULL::bpchar, p_status character varying DEFAULT NULL::character varying, p_age_group text DEFAULT NULL::text, p_sort_by text DEFAULT 'order_date'::text) RETURNS TABLE(order_id integer, order_date text, customer_name character varying, gender text, product_name character varying, category character varying, qty numeric, unit_price numeric, total_amount numeric, status character varying)
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;

    IF p_age_group NOT IN ('Under 18', '18-24', '25-34', '35-44', '45-54', '55+') THEN
        RAISE EXCEPTION 'Unknown age group: %.', p_age_group;
    END IF;

    IF p_sort_by IS NULL OR p_sort_by NOT IN
        ('order_date', 'number_of_orders', 'total_quantity_sold', 'total_spending', 'total_amount', 'customer_name', 'status') THEN
        RAISE EXCEPTION 'Unknown sort option: %.', p_sort_by;
    END IF;

    RETURN QUERY
    WITH items AS (
        SELECT so.id AS order_id, i.id AS item_id, so.order_datetime, so.status,
               m.username, m.gender, EXTRACT(YEAR FROM AGE(so.order_datetime, m.dob)) AS age_years,
               p.name, p.product_type, i.quantity, p.unit_price, i.quantity * p.unit_price AS amount
        FROM public.sale_order AS so
        JOIN public.sale_order_item AS i ON i.sale_order_id = so.id
        JOIN public.product AS p ON p.id = i.product_id
        LEFT JOIN public.member AS m ON m.id = so.member_id
        WHERE (p_start_date IS NULL OR so.order_datetime >= p_start_date)
          AND (p_end_date IS NULL OR so.order_datetime < p_end_date + INTERVAL '1 day')
          AND (p_product_type IS NULL OR p.product_type = p_product_type)
          AND (p_gender IS NULL OR m.gender = p_gender)
          AND (p_status IS NULL OR so.status = p_status)
    )
    SELECT d.order_id, TO_CHAR(d.order_datetime, 'FMDD-Mon-YY'), d.username,
           CASE d.gender WHEN 'F' THEN 'Female' WHEN 'M' THEN 'Male' ELSE d.gender::TEXT END,
           d.name, d.product_type, d.quantity, d.unit_price, d.amount, d.status
    FROM items AS d
    WHERE p_age_group IS NULL OR p_age_group = CASE
        WHEN d.age_years IS NULL THEN NULL
        WHEN d.age_years < 18 THEN 'Under 18'
        WHEN d.age_years < 25 THEN '18-24'
        WHEN d.age_years < 35 THEN '25-34'
        WHEN d.age_years < 45 THEN '35-44'
        WHEN d.age_years < 55 THEN '45-54'
        ELSE '55+'
    END
    ORDER BY
        CASE WHEN p_sort_by = 'customer_name' THEN d.username END ASC,
        CASE WHEN p_sort_by = 'status' THEN d.status END ASC,
        CASE WHEN p_sort_by = 'total_quantity_sold' THEN d.quantity END DESC,
        CASE WHEN p_sort_by IN ('total_spending', 'total_amount') THEN d.amount END DESC,
        -- Each detail row belongs to one order, so order counts tie.
        d.order_datetime DESC, d.order_id ASC, d.item_id ASC;
END;
$$;


--
-- TOC entry 247 (class 1255 OID 247250)
-- Name: get_sale_order_summary(date, date, character varying, character, character varying, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_summary(p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_product_type character varying DEFAULT NULL::character varying, p_gender character DEFAULT NULL::bpchar, p_status character varying DEFAULT NULL::character varying, p_age_group text DEFAULT NULL::text, p_group_by text DEFAULT 'all'::text, p_sort_by text DEFAULT 'order_date'::text) RETURNS TABLE(group_value text, latest_order_datetime timestamp without time zone, total_quantity_sold numeric, number_of_orders bigint, number_of_customers bigint, total_spending numeric, average_order_value numeric)
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;

    IF p_age_group NOT IN ('Under 18', '18-24', '25-34', '35-44', '45-54', '55+') THEN
        RAISE EXCEPTION 'Unknown age group: %.', p_age_group;
    END IF;

    IF p_group_by IS NULL OR p_group_by NOT IN
        ('all', 'gender', 'product_type', 'product', 'age_group', 'order_date', 'customer_name', 'status') THEN
        RAISE EXCEPTION 'Unknown grouping: %.', p_group_by;
    END IF;

    IF p_sort_by IS NULL OR p_sort_by NOT IN
        ('order_date', 'number_of_orders', 'total_quantity_sold', 'total_spending', 'total_amount', 'customer_name', 'status') THEN
        RAISE EXCEPTION 'Unknown sort option: %.', p_sort_by;
    END IF;

    IF p_sort_by IN ('customer_name', 'status') AND p_sort_by <> p_group_by THEN
        RAISE EXCEPTION 'Sorting by % requires grouping by %.', p_sort_by, p_sort_by;
    END IF;

    RETURN QUERY
    WITH matching_items AS (
        SELECT so.id AS order_id, m.id AS member_id, so.order_datetime, so.status,
               m.username, m.gender, p.product_type, p.id AS product_id, p.name AS product_name,
               CASE
                   WHEN m.dob IS NULL THEN NULL
                   WHEN EXTRACT(YEAR FROM AGE(so.order_datetime, m.dob)) < 18 THEN 'Under 18'
                   WHEN EXTRACT(YEAR FROM AGE(so.order_datetime, m.dob)) < 25 THEN '18-24'
                   WHEN EXTRACT(YEAR FROM AGE(so.order_datetime, m.dob)) < 35 THEN '25-34'
                   WHEN EXTRACT(YEAR FROM AGE(so.order_datetime, m.dob)) < 45 THEN '35-44'
                   WHEN EXTRACT(YEAR FROM AGE(so.order_datetime, m.dob)) < 55 THEN '45-54'
                   ELSE '55+'
               END AS age_group,
               CASE WHEN so.status = 'COMPLETED' THEN i.quantity ELSE 0 END AS sold_quantity,
               -- No purchase price is stored. Spending is estimated using current product prices.
               -- Incomplete orders have NULL spending so AVG skips them. A completed zero still counts.
               CASE WHEN so.status = 'COMPLETED' THEN p.unit_price * i.quantity END AS spending
        FROM public.sale_order AS so
        JOIN public.sale_order_item AS i ON i.sale_order_id = so.id
        JOIN public.product AS p ON p.id = i.product_id
        LEFT JOIN public.member AS m ON m.id = so.member_id
        WHERE (p_start_date IS NULL OR so.order_datetime >= p_start_date)
          AND (p_end_date IS NULL OR so.order_datetime < p_end_date + INTERVAL '1 day')
          AND (p_product_type IS NULL OR p.product_type = p_product_type)
          AND (p_gender IS NULL OR m.gender = p_gender)
          AND (p_status IS NULL OR so.status = p_status)
    ), order_totals AS (
        -- One subtotal per order in each group gives every completed order equal weight in AVG.
        SELECT CASE p_group_by
                   WHEN 'all' THEN 'All'
                   WHEN 'gender' THEN i.gender::TEXT
                   WHEN 'product_type' THEN i.product_type
                   WHEN 'product' THEN i.product_id::TEXT || ' - ' || COALESCE(i.product_name, '(unnamed)')
                   WHEN 'age_group' THEN i.age_group
                   WHEN 'order_date' THEN TO_CHAR(i.order_datetime, 'YYYY-MM-DD')
                   WHEN 'customer_name' THEN i.username
                   WHEN 'status' THEN i.status
               END AS bucket,
               i.order_id, i.member_id, i.order_datetime,
               SUM(i.sold_quantity) AS order_quantity,
               SUM(i.spending) AS order_spending
        FROM matching_items AS i
        WHERE p_age_group IS NULL OR i.age_group = p_age_group
        GROUP BY bucket, i.order_id, i.member_id, i.order_datetime
    ), summary AS (
        SELECT o.bucket, MAX(o.order_datetime) AS latest_date,
               SUM(o.order_quantity) AS quantity_sold,
               COUNT(DISTINCT o.order_id) AS order_count,
               COUNT(DISTINCT o.member_id) AS customer_count,
               COALESCE(SUM(o.order_spending), 0) AS spending,
               COALESCE(ROUND(AVG(o.order_spending), 2), 0) AS avg_order_value
        FROM order_totals AS o
        GROUP BY o.bucket
    )
    SELECT s.bucket, s.latest_date, s.quantity_sold, s.order_count,
           s.customer_count, s.spending, s.avg_order_value
    FROM summary AS s
    ORDER BY
        CASE WHEN p_sort_by = 'order_date' THEN s.latest_date END DESC,
        CASE WHEN p_sort_by = 'number_of_orders' THEN s.order_count END DESC,
        CASE WHEN p_sort_by = 'total_quantity_sold' THEN s.quantity_sold END DESC,
        CASE WHEN p_sort_by IN ('total_spending', 'total_amount') THEN s.spending END DESC,
        s.bucket ASC NULLS LAST;

    -- With no matches the dashboard still has one overall row of zero totals.
    IF NOT FOUND AND p_group_by = 'all' THEN
        RETURN QUERY SELECT 'All'::TEXT, NULL::TIMESTAMP, 0::NUMERIC,
                            0::BIGINT, 0::BIGINT, 0::NUMERIC, 0::NUMERIC;
    END IF;
END;
$$;


--
-- TOC entry 234 (class 1255 OID 246921)
-- Name: update_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_review(p_member_id integer, p_review_id integer, p_rating integer, p_review_text text) RETURNS integer
    LANGUAGE plpgsql
    AS $$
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
$$;


--
-- TOC entry 232 (class 1259 OID 238523)
-- Name: comment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.comment (
    id integer NOT NULL,
    review_id integer NOT NULL,
    member_id integer NOT NULL,
    parent_comment_id integer,
    comment_text text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT comment_comment_text_check CHECK ((length(TRIM(BOTH FROM comment_text)) > 0))
);


--
-- TOC entry 231 (class 1259 OID 238522)
-- Name: comment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.comment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5089 (class 0 OID 0)
-- Dependencies: 231
-- Name: comment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.comment_id_seq OWNED BY public.comment.id;


--
-- TOC entry 219 (class 1259 OID 229734)
-- Name: member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(50) NOT NULL,
    dob date NOT NULL,
    password character varying(255) NOT NULL,
    role integer NOT NULL,
    gender character(1) NOT NULL
);


--
-- TOC entry 220 (class 1259 OID 229744)
-- Name: member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5090 (class 0 OID 0)
-- Dependencies: 220
-- Name: member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_id_seq OWNED BY public.member.id;


--
-- TOC entry 221 (class 1259 OID 229745)
-- Name: member_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_role (
    id integer NOT NULL,
    name character varying(25)
);


--
-- TOC entry 222 (class 1259 OID 229749)
-- Name: member_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_role_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5091 (class 0 OID 0)
-- Dependencies: 222
-- Name: member_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_role_id_seq OWNED BY public.member_role.id;


--
-- TOC entry 223 (class 1259 OID 229750)
-- Name: product; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product (
    id integer NOT NULL,
    name character varying(255),
    description text,
    unit_price numeric NOT NULL,
    stock_quantity numeric DEFAULT 0 NOT NULL,
    country character varying(100),
    product_type character varying(50),
    image_url character varying(255) DEFAULT '/images/product.png'::character varying,
    manufactured_on timestamp without time zone
);


--
-- TOC entry 224 (class 1259 OID 229760)
-- Name: product_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5092 (class 0 OID 0)
-- Dependencies: 224
-- Name: product_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_id_seq OWNED BY public.product.id;


--
-- TOC entry 230 (class 1259 OID 238493)
-- Name: review; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review (
    id integer NOT NULL,
    member_id integer NOT NULL,
    product_id integer NOT NULL,
    rating integer NOT NULL,
    review_text text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT review_rating_check CHECK (((rating >= 1) AND (rating <= 5))),
    CONSTRAINT review_review_text_check CHECK ((length(TRIM(BOTH FROM review_text)) > 0))
);


--
-- TOC entry 229 (class 1259 OID 238492)
-- Name: review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5093 (class 0 OID 0)
-- Dependencies: 229
-- Name: review_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_id_seq OWNED BY public.review.id;


--
-- TOC entry 225 (class 1259 OID 229761)
-- Name: sale_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order (
    id integer NOT NULL,
    member_id integer,
    order_datetime timestamp without time zone NOT NULL,
    status character varying(10)
);


--
-- TOC entry 226 (class 1259 OID 229766)
-- Name: sale_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5094 (class 0 OID 0)
-- Dependencies: 226
-- Name: sale_order_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_id_seq OWNED BY public.sale_order.id;


--
-- TOC entry 227 (class 1259 OID 229767)
-- Name: sale_order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order_item (
    id integer NOT NULL,
    sale_order_id integer NOT NULL,
    product_id integer NOT NULL,
    quantity numeric NOT NULL
);


--
-- TOC entry 228 (class 1259 OID 229776)
-- Name: sale_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_item_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5095 (class 0 OID 0)
-- Dependencies: 228
-- Name: sale_order_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_item_id_seq OWNED BY public.sale_order_item.id;


--
-- TOC entry 4905 (class 2604 OID 238526)
-- Name: comment id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment ALTER COLUMN id SET DEFAULT nextval('public.comment_id_seq'::regclass);


--
-- TOC entry 4895 (class 2604 OID 229777)
-- Name: member id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member ALTER COLUMN id SET DEFAULT nextval('public.member_id_seq'::regclass);


--
-- TOC entry 4896 (class 2604 OID 229778)
-- Name: member_role id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role ALTER COLUMN id SET DEFAULT nextval('public.member_role_id_seq'::regclass);


--
-- TOC entry 4897 (class 2604 OID 229779)
-- Name: product id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product ALTER COLUMN id SET DEFAULT nextval('public.product_id_seq'::regclass);


--
-- TOC entry 4902 (class 2604 OID 238496)
-- Name: review id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review ALTER COLUMN id SET DEFAULT nextval('public.review_id_seq'::regclass);


--
-- TOC entry 4900 (class 2604 OID 229780)
-- Name: sale_order id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order ALTER COLUMN id SET DEFAULT nextval('public.sale_order_id_seq'::regclass);


--
-- TOC entry 4901 (class 2604 OID 229781)
-- Name: sale_order_item id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item ALTER COLUMN id SET DEFAULT nextval('public.sale_order_item_id_seq'::regclass);


--
-- TOC entry 4927 (class 2606 OID 238537)
-- Name: comment comment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_pkey PRIMARY KEY (id);


--
-- TOC entry 4911 (class 2606 OID 229783)
-- Name: member member_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_email_key UNIQUE (email);


--
-- TOC entry 4913 (class 2606 OID 229785)
-- Name: member member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_pkey PRIMARY KEY (id);


--
-- TOC entry 4917 (class 2606 OID 229787)
-- Name: member_role member_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role
    ADD CONSTRAINT member_role_pkey PRIMARY KEY (id);


--
-- TOC entry 4915 (class 2606 OID 229789)
-- Name: member member_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_username_key UNIQUE (username);


--
-- TOC entry 4919 (class 2606 OID 229791)
-- Name: product product_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product
    ADD CONSTRAINT product_pkey PRIMARY KEY (id);


--
-- TOC entry 4925 (class 2606 OID 238511)
-- Name: review review_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_pkey PRIMARY KEY (id);


--
-- TOC entry 4923 (class 2606 OID 229793)
-- Name: sale_order_item sale_order_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT sale_order_item_pkey PRIMARY KEY (id);


--
-- TOC entry 4921 (class 2606 OID 229795)
-- Name: sale_order sale_order_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT sale_order_pkey PRIMARY KEY (id);


--
-- TOC entry 4934 (class 2606 OID 238543)
-- Name: comment comment_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4935 (class 2606 OID 238548)
-- Name: comment comment_parent_comment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_parent_comment_id_fkey FOREIGN KEY (parent_comment_id) REFERENCES public.comment(id);


--
-- TOC entry 4936 (class 2606 OID 238538)
-- Name: comment comment_review_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE;


--
-- TOC entry 4928 (class 2606 OID 229796)
-- Name: member fk_member_role_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id);


--
-- TOC entry 4930 (class 2606 OID 229801)
-- Name: sale_order_item fk_sale_order_item_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- TOC entry 4931 (class 2606 OID 229806)
-- Name: sale_order_item fk_sale_order_item_sale_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id);


--
-- TOC entry 4929 (class 2606 OID 229811)
-- Name: sale_order fk_sale_order_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4932 (class 2606 OID 238512)
-- Name: review review_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4933 (class 2606 OID 238517)
-- Name: review review_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.product(id);


-- Completed on 2026-12-31 12:26:17

--
-- PostgreSQL database dump complete
--

\unrestrict 2gvc6dF1VeZQxQfsw6wxgshOveESlrBOOUNmz7EueKsRrXkV6ASMFIeIt7gdZsu

