/* Drop everything to rerun script as needed */
DROP TABLE IF EXISTS parts CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS machines CASCADE;
DROP TABLE IF EXISTS frame_machine_errors CASCADE;
DROP TABLE IF EXISTS seat_machine_errors CASCADE;
DROP TABLE IF EXISTS wheel_machine_errors CASCADE;
DROP TABLE IF EXISTS production_schedule CASCADE;
DROP TABLE IF EXISTS hourly_production CASCADE;

DROP INDEX IF EXISTS idx_hourly_prod_machine_time;
DROP INDEX IF EXISTS idx_hourly_prod_part;

/* Create dimension and fact tables */
CREATE TABLE IF NOT EXISTS parts (
	part_id VARCHAR(50) PRIMARY KEY,
	description VARCHAR(100),
	category VARCHAR(50),
	avg_cost_per_part DECIMAL(10, 2),
	avg_qty_per_hr DECIMAL(10, 2)
);

CREATE TABLE IF NOT EXISTS products (
	product_id VARCHAR(50) PRIMARY KEY,
	description VARCHAR(100), 
	frame VARCHAR(50) REFERENCES parts(part_id),
	seat VARCHAR(50) REFERENCES parts(part_id),
	wheels VARCHAR(50) REFERENCES parts(part_id),
	avg_total_cost DECIMAL(10, 2),
	sales_price DECIMAL(10,2),
	avg_gross_profit DECIMAL(10,2)
);

CREATE TABLE IF NOT EXISTS machines (
	machine_id VARCHAR(50) PRIMARY KEY,
	machine_name VARCHAR(50),
	parts_category VARCHAR(50),
	prob_running_next_hr DECIMAL(3, 2),
	changeover_time_mins INT,
	error_code_1_prob DECIMAL(3, 2) CHECK (error_code_1_prob BETWEEN 0 AND 1),
	error_code_2_prob DECIMAL(3, 2) CHECK (error_code_2_prob BETWEEN 0 AND 1),
	error_code_3_prob DECIMAL(3, 2) CHECK (error_code_3_prob BETWEEN 0 AND 1),
	error_code_4_prob DECIMAL(3, 2) CHECK (error_code_4_prob BETWEEN 0 AND 1),
	avg_cost_per_hr_running DECIMAL(10, 2) CHECK (avg_cost_per_hr_running > 0),
	avg_cost_per_hr_down DECIMAL(10, 2) CHECK (avg_cost_per_hr_down > 0),
	materials_share DECIMAL (3, 2) DEFAULT 0.25 CHECK (materials_share BETWEEN 0 AND 1)
);

CREATE TABLE IF NOT EXISTS frame_machine_errors (
	error_code VARCHAR(50) PRIMARY KEY,
	error_description VARCHAR(50),
	typical_downtime_mins INT,
	per_interval_recovery DECIMAL(10, 2) CHECK (per_interval_recovery BETWEEN 0 AND 1)
);

CREATE TABLE IF NOT EXISTS seat_machine_errors (
	error_code VARCHAR(50) PRIMARY KEY,
	error_description VARCHAR(50),
	typical_downtime_mins INT,
	per_interval_recovery DECIMAL(10, 2)
);

CREATE TABLE IF NOT EXISTS wheel_machine_errors (
	error_code VARCHAR(50) PRIMARY KEY, 
	error_description VARCHAR(50),
	typical_downtime_mins INT,
	per_interval_recovery DECIMAL(10, 2)
);

CREATE TABLE IF NOT EXISTS production_schedule (
	week_of DATE NOT NULL,
	product_id VARCHAR(50) REFERENCES products(product_id),
	quantity INT,
	PRIMARY KEY (week_of, product_id),
	CHECK (EXTRACT(ISODOW FROM week_of) = 1)  
);

CREATE UNIQUE INDEX IF NOT EXISTS ux_production_schedule_week_product
  ON production_schedule (week_of, product_id);

CREATE TABLE IF NOT EXISTS hourly_production (
	id BIGSERIAL PRIMARY KEY,
	datetime TIMESTAMP,
	machine_id VARCHAR(50) REFERENCES machines(machine_id),
	part_id VARCHAR(50) REFERENCES parts(part_id),
	quantity INT,
	machine_status VARCHAR(50),
	percent_of_product_complete INT,
	percent_of_weekly_schedule INT
);

/* Create some indexes which will speed up certain queries later on */
CREATE INDEX IF NOT EXISTS idx_hourly_prod_machine_time
ON hourly_production(machine_id, datetime);

CREATE INDEX IF NOT EXISTS idx_hourly_prod_part
ON hourly_production(part_id);

/* Create parts in the parts table */
INSERT INTO parts (part_id, description, category, avg_qty_per_hr) VALUES
	('F1', 'Commuter',    'Frame',  6),
	('F2', 'Gravel',      'Frame',  5),
	('F3', 'Trail',       'Frame',  4),
	('F4', 'Hybrid',      'Frame',  3),
	('S1', 'Race',        'Seat',  9),
	('S2', 'Endurance',   'Seat',   7),
	('S3', 'Comfort Gel', 'Seat',   5),
	('W1', 'Swift',       'Wheel', 14),
	('W2', 'Rugged',      'Wheel', 12),
	('W3', 'Nimble',      'Wheel', 10), 
	('W4', 'Grippy',      'Wheel', 9),
	('W5', 'Smooth',      'Wheel', 8);

/* Create products as composites of parts */
INSERT INTO products (product_id, frame, seat, wheels) VALUES
	('F1-S1-W1', 'F1', 'S1', 'W1'),
	('F1-S1-W2', 'F1', 'S1', 'W2'),
	('F1-S1-W3', 'F1', 'S1', 'W3'),
	('F1-S1-W4', 'F1', 'S1', 'W4'),
	('F1-S1-W5', 'F1', 'S1', 'W5'),
	('F1-S2-W1', 'F1', 'S2', 'W1'),
	('F1-S2-W2', 'F1', 'S2', 'W2'),
	('F1-S2-W3', 'F1', 'S2', 'W3'),
	('F1-S2-W4', 'F1', 'S2', 'W4'),
	('F1-S2-W5', 'F1', 'S2', 'W5'),
	('F1-S3-W1', 'F1', 'S3', 'W1'),
	('F1-S3-W2', 'F1', 'S3', 'W2'),
	('F1-S3-W3', 'F1', 'S3', 'W3'),
	('F1-S3-W4', 'F1', 'S3', 'W4'),
	('F1-S3-W5', 'F1', 'S3', 'W5'),
	
	('F2-S1-W1', 'F2', 'S1', 'W1'),
	('F2-S1-W2', 'F2', 'S1', 'W2'),
	('F2-S1-W3', 'F2', 'S1', 'W3'),
	('F2-S1-W4', 'F2', 'S1', 'W4'),
	('F2-S1-W5', 'F2', 'S1', 'W5'),
	('F2-S2-W1', 'F2', 'S2', 'W1'),
	('F2-S2-W2', 'F2', 'S2', 'W2'),
	('F2-S2-W3', 'F2', 'S2', 'W3'),
	('F2-S2-W4', 'F2', 'S2', 'W4'),
	('F2-S2-W5', 'F2', 'S2', 'W5'),
	('F2-S3-W1', 'F2', 'S3', 'W1'),
	('F2-S3-W2', 'F2', 'S3', 'W2'),
	('F2-S3-W3', 'F2', 'S3', 'W3'),
	('F2-S3-W4', 'F2', 'S3', 'W4'),
	('F2-S3-W5', 'F2', 'S3', 'W5'),

	('F3-S1-W1', 'F3', 'S1', 'W1'),
	('F3-S1-W2', 'F3', 'S1', 'W2'),
	('F3-S1-W3', 'F3', 'S1', 'W3'),
	('F3-S1-W4', 'F3', 'S1', 'W4'),
	('F3-S1-W5', 'F3', 'S1', 'W5'),
	('F3-S2-W1', 'F3', 'S2', 'W1'),
	('F3-S2-W2', 'F3', 'S2', 'W2'),
	('F3-S2-W3', 'F3', 'S2', 'W3'),
	('F3-S2-W4', 'F3', 'S2', 'W4'),
	('F3-S2-W5', 'F3', 'S2', 'W5'),
	('F3-S3-W1', 'F3', 'S3', 'W1'),
	('F3-S3-W2', 'F3', 'S3', 'W2'),
	('F3-S3-W3', 'F3', 'S3', 'W3'),
	('F3-S3-W4', 'F3', 'S3', 'W4'),
	('F3-S3-W5', 'F3', 'S3', 'W5'),

	('F4-S1-W1', 'F4', 'S1', 'W1'),
	('F4-S1-W2', 'F4', 'S1', 'W2'),
	('F4-S1-W3', 'F4', 'S1', 'W3'),
	('F4-S1-W4', 'F4', 'S1', 'W4'),
	('F4-S1-W5', 'F4', 'S1', 'W5'),
	('F4-S2-W1', 'F4', 'S2', 'W1'),
	('F4-S2-W2', 'F4', 'S2', 'W2'),
	('F4-S2-W3', 'F4', 'S2', 'W3'),
	('F4-S2-W4', 'F4', 'S2', 'W4'),
	('F4-S2-W5', 'F4', 'S2', 'W5'),
	('F4-S3-W1', 'F4', 'S3', 'W1'),
	('F4-S3-W2', 'F4', 'S3', 'W2'),
	('F4-S3-W3', 'F4', 'S3', 'W3'),
	('F4-S3-W4', 'F4', 'S3', 'W4'),
	('F4-S3-W5', 'F4', 'S3', 'W5');

/* Set machine specs */
INSERT INTO machines (machine_id, machine_name, parts_category, prob_running_next_hr, changeover_time_mins, error_code_1_prob, error_code_2_prob, error_code_3_prob, error_code_4_prob, avg_cost_per_hr_running, materials_share) VALUES
	('FRAME-01', 'Frame Machine', 'Frame', 0.98, 120, 0.4, 0.3, 0.25, 0.5, 6170.90/16, 0.50),
	('SEAT-01', 'Seat Machine', 'Seat', 0.95, 60, 0.8, 0.1, 0.5, 0.5, 4853.45/20, 0.45),
	('WHEEL-01', 'Wheel Machine', 'Wheel', 0.90, 90, 0.25, 0.25, 0.25, 0.25, 3089.10/18, 0.25);

UPDATE machines
SET avg_cost_per_hr_down = (1 - materials_share) * avg_cost_per_hr_running;

/* Define error codes for machines */
INSERT INTO frame_machine_errors (error_code, error_description, typical_downtime_mins) VALUES
	('error_code_1', 'Weld misalignment',		180),
	('error_code_2', 'Jig calibration drift', 	120),
	('error_code_3', 'Feed jam', 				120),
	('error_code_4', 'Torch overheating', 		60);

INSERT INTO seat_machine_errors (error_code, error_description, typical_downtime_mins) VALUES
	('error_code_1', 'Thread break', 				180),
	('error_code_2', 'Foam cutter misalignment', 	120),
	('error_code_3', 'Staple gun jam', 				120),
	('error_code_4', 'Cover fit/tear detected', 	60);

INSERT INTO wheel_machine_errors (error_code, error_description, typical_downtime_mins) VALUES
	('error_code_1', 'Spoke feeder jam', 			180),
	('error_code_2', 'Hub feeder mispick', 			120),
	('error_code_3', 'Rim runout above tolerance',  120),
	('error_code_4', 'Truing sensor fault', 		60);

UPDATE frame_machine_errors 
SET per_interval_recovery = 60.0 / (60 + typical_downtime_mins);

UPDATE seat_machine_errors 
SET per_interval_recovery = 60.0 / (60 + typical_downtime_mins);

UPDATE wheel_machine_errors 
SET per_interval_recovery = 60.0 / (60 + typical_downtime_mins);

/* Calculate average cost per part in parts table */
WITH AvgCostPerPart AS (
	SELECT 
		p.part_id AS part_id,
		m.avg_cost_per_hr_running / NULLIF(p.avg_qty_per_hr, 0) AS avg_cost_per_part
	FROM parts p
	LEFT JOIN machines m
	ON p.category = m.parts_category
)

UPDATE parts p
SET avg_cost_per_part = a.avg_cost_per_part
FROM AvgCostPerPart a
WHERE p.part_id = a.part_id;

/* Define convention by which to name bicycles */
WITH ProductFrames AS (
	SELECT 
		pr.product_id, pa.description
	FROM products pr
	LEFT JOIN parts pa
	ON pr.frame = pa.part_id
),

ProductSeats AS (
	SELECT 
		pr.product_id, pa.description
	FROM products pr
	LEFT JOIN parts pa
	ON pr.seat = pa.part_id
),

ProductWheels AS (
	SELECT 
		pr.product_id, pa.description
	FROM products pr
	LEFT JOIN parts pa
	ON pr.wheels = pa.part_id
),

ProductDescription AS (
	SELECT
		f.product_id,
		f.description AS frame_desc,
		s.description AS seat_desc,
		w.description AS wheel_desc
	FROM ProductFrames f
	LEFT JOIN ProductSeats s
	ON f.product_id = s.product_id
	LEFT JOIN ProductWheels w 
	ON f.product_id = w.product_id
)

UPDATE products p
SET description = d.frame_desc || ' Bike with ' || d.seat_desc || ' Seat and ' || d.wheel_desc || ' Wheels'
FROM ProductDescription d
WHERE p.product_id = d.product_id;

/* Calculate average total cost for bicycles */
WITH FrameCost AS (
	SELECT
		pr.product_id,
		pa.part_id,
		pa.avg_cost_per_part AS frame_cost
	FROM products pr
	LEFT JOIN parts pa
	ON pr.frame = pa.part_id
),

SeatCost AS (
	SELECT
		pr.product_id,
		pa.part_id,
		pa.avg_cost_per_part AS seat_cost
	FROM products pr
	LEFT JOIN parts pa
	ON pr.seat = pa.part_id
),

WheelCost AS (
	SELECT
		pr.product_id,
		pa.part_id,
		pa.avg_cost_per_part AS wheel_cost
	FROM products pr
	LEFT JOIN parts pa
	ON pr.wheels = pa.part_id
),

ProductCost AS (
	SELECT
		f.product_id,
		f.frame_cost,
		s.seat_cost,
		w.wheel_cost * 2 AS wheel_set_cost
	FROM FrameCost f
	LEFT JOIN SeatCost s
	ON f.product_id = s.product_id
	LEFT JOIN WheelCost w
	ON f.product_id = w.product_id
)

UPDATE products p
SET avg_total_cost = c.frame_cost + c.seat_cost + c.wheel_set_cost
FROM ProductCost c
WHERE p.product_id = c.product_id;

/* Use average total cost to set sale price */
UPDATE products
SET sales_price =
	CASE
		WHEN frame = 'F1'
		THEN avg_total_cost * 1.8
		WHEN frame = 'F2' 
		THEN avg_total_cost * 2
		WHEN frame = 'F3'
		THEN avg_total_cost * 2.1
		WHEN frame = 'F4'
		THEN avg_total_cost * 2.2
		ELSE avg_total_cost * 2.5
	END;

/* Calculate average gross profit */
UPDATE products
SET avg_gross_profit = sales_price - avg_total_cost;

/* Add standalone seats and wheels to products list */
INSERT INTO products (product_id, description, seat, wheels) 
	SELECT 
		part_id AS product_id,
		CASE
			WHEN category = 'Seat'
			THEN description || ' Seat'
			WHEN category = 'Wheel'
			THEN description || ' Wheel'
			ELSE 'OTHER'
		END AS description,
		CASE 
			WHEN category = 'Seat'
			THEN part_id
			ELSE NULL
		END AS seat,
		CASE 
			WHEN category = 'Wheel'
			THEN part_id
			ELSE NULL
		END AS wheels
	FROM parts
	WHERE category IN ('Seat', 'Wheel');

/* Get average total cost for seats and wheels from parts table */
UPDATE products pr
SET avg_total_cost = pa.avg_cost_per_part
FROM parts pa
WHERE pr.product_id = pa.part_id
AND seat IS NOT NULL;

UPDATE products pr
SET avg_total_cost = pa.avg_cost_per_part
FROM parts pa
WHERE pr.product_id = pa.part_id
AND wheels IS NOT NULL;

/* Set price of seats and wheels */
UPDATE products
SET sales_price = 2.5 * avg_total_cost
WHERE frame IS NULL;

/* Calculate average profit from seats and wheels */
UPDATE products
SET avg_gross_profit = sales_price - avg_total_cost
WHERE frame IS NULL;
