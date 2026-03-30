-- =========================================================
-- Challenge Extensions for Levant Tech Solutions
-- Put this in a separate file: extensions.sql
-- =========================================================

-- ---------------------------------------------------------
-- Extension setup:
-- Add department_id to projects so Tier 1 cross-department
-- analysis and Tier 2 function can work cleanly.
-- ---------------------------------------------------------

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_name = 'projects'
          AND column_name = 'department_id'
    ) THEN
        ALTER TABLE projects ADD COLUMN department_id INT;
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'projects_department_id_fkey'
    ) THEN
        ALTER TABLE projects
        ADD CONSTRAINT projects_department_id_fkey
        FOREIGN KEY (department_id)
        REFERENCES departments(department_id);
    END IF;
END $$;

-- Sample mapping for existing projects
UPDATE projects
SET department_id = CASE project_id
    WHEN 1 THEN 8   -- Customer Portal Redesign
    WHEN 2 THEN 1   -- Data Warehouse Migration
    WHEN 3 THEN 1   -- Mobile App Launch
    WHEN 4 THEN 2   -- Marketing Automation Platform
    WHEN 5 THEN 7   -- AI Recommendation Engine
    WHEN 6 THEN 6   -- ERP System Upgrade
    WHEN 7 THEN 3   -- Regional Expansion Analytics
    WHEN 8 THEN 1   -- Cloud Infrastructure Migration
    WHEN 9 THEN 4   -- Employee Training Portal
    WHEN 10 THEN 6  -- Supply Chain Optimization
    WHEN 11 THEN 1  -- Cybersecurity Audit
    WHEN 12 THEN 1  -- API Gateway Redesign
    WHEN 13 THEN 8  -- Customer Feedback Analytics
    WHEN 14 THEN 7  -- Blockchain Pilot
    WHEN 15 THEN 7  -- Quantum Computing Research
END
WHERE department_id IS NULL;

-- =========================================================
-- Tier 1 — Complex Analytics Queries
-- =========================================================

-- 1) At-risk projects:
-- Projects where allocated hours exceed 80% of project budget.
SELECT
    p.project_id,
    p.name AS project_name,
    p.budget,
    COALESCE(SUM(pa.hours_allocated), 0) AS total_allocated_hours,
    ROUND(
        COALESCE(SUM(pa.hours_allocated), 0) * 100.0 / NULLIF(p.budget, 0),
        2
    ) AS allocation_pct_of_budget
FROM projects p
LEFT JOIN project_assignments pa
    ON p.project_id = pa.project_id
GROUP BY p.project_id, p.name, p.budget
HAVING COALESCE(SUM(pa.hours_allocated), 0) > p.budget * 0.80
ORDER BY allocation_pct_of_budget DESC, total_allocated_hours DESC;


-- 2) Cross-department assignments:
-- Employees assigned to projects outside their home department.
SELECT
    e.employee_id,
    e.first_name || ' ' || e.last_name AS employee_name,
    ed.name AS employee_department,
    p.project_id,
    p.name AS project_name,
    pd.name AS project_department,
    pa.hours_allocated
FROM project_assignments pa
JOIN employees e
    ON pa.employee_id = e.employee_id
JOIN projects p
    ON pa.project_id = p.project_id
JOIN departments ed
    ON e.department_id = ed.department_id
JOIN departments pd
    ON p.department_id = pd.department_id
WHERE e.department_id <> p.department_id
ORDER BY employee_name, project_name;


-- =========================================================
-- Tier 2 — Dynamic Reporting with Views and Functions
-- =========================================================

-- 1) Department summary view
CREATE OR REPLACE VIEW department_summary_view AS
SELECT
    d.department_id,
    d.name AS department_name,
    d.location,
    COUNT(e.employee_id) AS employee_count,
    COALESCE(SUM(e.salary), 0) AS total_salary,
    ROUND(COALESCE(AVG(e.salary), 0), 2) AS average_salary
FROM departments d
LEFT JOIN employees e
    ON d.department_id = e.department_id
GROUP BY d.department_id, d.name, d.location;


-- 2) Project status view
CREATE OR REPLACE VIEW project_status_view AS
SELECT
    p.project_id,
    p.name AS project_name,
    d.name AS department_name,
    p.start_date,
    p.end_date,
    p.budget,
    COUNT(DISTINCT pa.employee_id) AS assigned_employee_count,
    COALESCE(SUM(pa.hours_allocated), 0) AS total_hours_allocated,
    ROUND(
        COALESCE(SUM(pa.hours_allocated), 0) * 100.0 / NULLIF(p.budget, 0),
        2
    ) AS budget_utilization_pct,
    CASE
        WHEN p.end_date IS NULL OR p.end_date >= CURRENT_DATE THEN 'Active'
        ELSE 'Completed'
    END AS project_status
FROM projects p
LEFT JOIN departments d
    ON p.department_id = d.department_id
LEFT JOIN project_assignments pa
    ON p.project_id = pa.project_id
GROUP BY
    p.project_id, p.name, d.name, p.start_date, p.end_date, p.budget;


-- 3) Materialized view example
DROP MATERIALIZED VIEW IF EXISTS department_summary_mv;

CREATE MATERIALIZED VIEW department_summary_mv AS
SELECT *
FROM department_summary_view;

-- Refresh when needed
-- REFRESH MATERIALIZED VIEW department_summary_mv;


-- 4) PL/pgSQL function returning JSON
CREATE OR REPLACE FUNCTION get_department_snapshot(p_department_name TEXT)
RETURNS JSONB
LANGUAGE plpgsql
AS $$
DECLARE
    result JSONB;
BEGIN
    SELECT jsonb_build_object(
        'department_name', d.name,
        'employee_count',
            (SELECT COUNT(*)
             FROM employees e
             WHERE e.department_id = d.department_id),
        'total_salary',
            (SELECT COALESCE(SUM(e.salary), 0)
             FROM employees e
             WHERE e.department_id = d.department_id),
        'active_projects',
            (SELECT COUNT(*)
             FROM projects p
             WHERE p.department_id = d.department_id
               AND (p.end_date IS NULL OR p.end_date >= CURRENT_DATE))
    )
    INTO result
    FROM departments d
    WHERE d.name = p_department_name;

    RETURN COALESCE(
        result,
        jsonb_build_object('error', 'Department not found')
    );
END;
$$;

-- Example call from psql:
-- SELECT get_department_snapshot('Engineering');


-- =========================================================
-- Tier 3 — Schema Evolution and Migration
-- =========================================================

DROP TABLE IF EXISTS salary_history;

CREATE TABLE salary_history (
    history_id SERIAL PRIMARY KEY,
    employee_id INT NOT NULL REFERENCES employees(employee_id) ON DELETE CASCADE,
    salary NUMERIC(10,2) NOT NULL CHECK (salary > 0),
    effective_date DATE NOT NULL,
    end_date DATE,
    change_reason VARCHAR(100) DEFAULT 'Salary update',
    CONSTRAINT uq_salary_history UNIQUE (employee_id, effective_date),
    CONSTRAINT chk_salary_dates CHECK (
        end_date IS NULL OR end_date >= effective_date
    )
);

-- Baseline salary record (for employees hired on or before 2023-12-31)
INSERT INTO salary_history (employee_id, salary, effective_date, end_date, change_reason)
SELECT
    employee_id,
    ROUND(salary * 0.82, 2),
    hire_date,
    LEAST((hire_date + INTERVAL '11 months')::date, DATE '2023-12-31'),
    'Backfilled baseline salary'
FROM employees
WHERE hire_date <= DATE '2023-12-31';

-- Mid salary record (only when the effective date fits inside 2024)
INSERT INTO salary_history (employee_id, salary, effective_date, end_date, change_reason)
SELECT
    employee_id,
    ROUND(salary * 0.90, 2),
    GREATEST((hire_date + INTERVAL '12 months')::date, DATE '2024-01-01'),
    DATE '2024-12-31',
    'Backfilled annual raise'
FROM employees
WHERE GREATEST((hire_date + INTERVAL '12 months')::date, DATE '2024-01-01') <= DATE '2024-12-31';

-- Current salary record
INSERT INTO salary_history (employee_id, salary, effective_date, end_date, change_reason)
SELECT
    employee_id,
    salary,
    GREATEST((hire_date + INTERVAL '24 months')::date, DATE '2025-01-01'),
    NULL,
    'Current salary'
FROM employees;

-- Migration script example (simple one-record snapshot)
-- INSERT INTO salary_history (employee_id, salary, effective_date, end_date, change_reason)
-- SELECT
--     employee_id,
--     salary,
--     hire_date,
--     NULL,
--     'Initial migration snapshot'
-- FROM employees;

-- Salary growth rate by department over time
WITH first_salary AS (
    SELECT
        e.department_id,
        sh.employee_id,
        sh.salary,
        ROW_NUMBER() OVER (
            PARTITION BY sh.employee_id
            ORDER BY sh.effective_date ASC
        ) AS rn
    FROM salary_history sh
    JOIN employees e
        ON sh.employee_id = e.employee_id
),
latest_salary AS (
    SELECT
        e.department_id,
        sh.employee_id,
        sh.salary,
        ROW_NUMBER() OVER (
            PARTITION BY sh.employee_id
            ORDER BY sh.effective_date DESC
        ) AS rn
    FROM salary_history sh
    JOIN employees e
        ON sh.employee_id = e.employee_id
),
dept_growth AS (
    SELECT
        d.name AS department_name,
        AVG(fs.salary) AS avg_start_salary,
        AVG(ls.salary) AS avg_latest_salary
    FROM departments d
    JOIN first_salary fs
        ON d.department_id = fs.department_id
       AND fs.rn = 1
    JOIN latest_salary ls
        ON d.department_id = ls.department_id
       AND ls.rn = 1
       AND fs.employee_id = ls.employee_id
    GROUP BY d.name
)
SELECT
    department_name,
    ROUND(avg_start_salary, 2) AS avg_start_salary,
    ROUND(avg_latest_salary, 2) AS avg_latest_salary,
    ROUND(
        (avg_latest_salary - avg_start_salary) * 100.0 / NULLIF(avg_start_salary, 0),
        2
    ) AS salary_growth_pct
FROM dept_growth
ORDER BY salary_growth_pct DESC;

-- Employees due for salary review
SELECT
    e.employee_id,
    e.first_name || ' ' || e.last_name AS employee_name,
    d.name AS department_name,
    MAX(sh.effective_date) AS last_salary_change
FROM salary_history sh
JOIN employees e
    ON sh.employee_id = e.employee_id
JOIN departments d
    ON e.department_id = d.department_id
GROUP BY e.employee_id, e.first_name, e.last_name, d.name
HAVING MAX(sh.effective_date) <= CURRENT_DATE - INTERVAL '12 months'
ORDER BY last_salary_change ASC;