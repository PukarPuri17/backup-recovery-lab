CREATE TABLE equipment (
    id          serial PRIMARY KEY,
    tag         text NOT NULL UNIQUE,
    kind        text NOT NULL,
    assigned_to text,
    bought_on   date NOT NULL
);
INSERT INTO equipment (tag, kind, assigned_to, bought_on)
SELECT 'PL-' || lpad(n::text, 6, '0'),
       (ARRAY['Laptop', 'Monitor', 'Dock', 'Phone', 'Printer'])[1 + n % 5],
       'user' || (n % 400),
       date '2021-01-01' + (n % 1800)
FROM generate_series(1, 50000) AS n;
