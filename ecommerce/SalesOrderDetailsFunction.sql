-- Optional filters match the summary. An order can contribute several item rows.
CREATE OR REPLACE FUNCTION public.get_sale_order_details(
    p_start_date DATE DEFAULT NULL,
    p_end_date DATE DEFAULT NULL,
    p_product_type VARCHAR DEFAULT NULL,
    p_gender CHAR DEFAULT NULL,
    p_status VARCHAR DEFAULT NULL,
    p_age_group TEXT DEFAULT NULL,
    p_sort_by TEXT DEFAULT 'order_date'
)
RETURNS TABLE (
    order_id INTEGER, order_date TEXT, customer_name VARCHAR, gender TEXT,
    product_name VARCHAR, category VARCHAR, qty NUMERIC, unit_price NUMERIC,
    total_amount NUMERIC, status VARCHAR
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
$$
LANGUAGE plpgsql;
