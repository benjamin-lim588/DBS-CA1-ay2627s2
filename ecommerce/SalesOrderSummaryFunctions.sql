-- Omit a filter (or pass NULL) to include all its values. Both dates are inclusive.
-- Each result row represents one group. The default 'all' gives the dashboard totals.
CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_start_date DATE DEFAULT NULL,
    p_end_date DATE DEFAULT NULL,
    p_product_type VARCHAR DEFAULT NULL,
    p_gender CHAR DEFAULT NULL,
    p_status VARCHAR DEFAULT NULL,
    p_age_group TEXT DEFAULT NULL,
    p_group_by TEXT DEFAULT 'all',
    p_sort_by TEXT DEFAULT 'order_date'
)
RETURNS TABLE (
    group_value TEXT,
    latest_order_datetime TIMESTAMP,
    total_quantity_sold NUMERIC,
    number_of_orders BIGINT,
    number_of_customers BIGINT,
    total_spending NUMERIC,
    average_order_value NUMERIC
)
AS
$$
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
$$
LANGUAGE plpgsql;
