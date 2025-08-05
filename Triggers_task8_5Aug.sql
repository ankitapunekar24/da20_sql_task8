select * from college

select * from student

INSERT INTO public.student(name, mob, age, college_id, email, status)
VALUES 
  ('Alice Johnson', '9876543210', 21, 101, 'alice.johnson@example.com', 'pass'),
  ('Bob Smith', '9123456789', 22, 102, 'bob.smith@example.com', 'pass'),
  ('Charlie Brown', '9988776655', 20, 103, 'charlie.brown@example.com', 'fail'),
  ('Diana Prince', '9786543210', 23, 101, 'diana.prince@example.com', 'pass'),
  ('Ethan Hunt', '9123987654', 21, 104, 'ethan.hunt@example.com', 'grace'),
  ('Fiona Gallagher', '9001234567', 19, 105, 'fiona.g@example.com', 'fail'),
  ('George Martin', '9789012345', 22, 103, 'george.m@example.com', 'pass'),
  ('Hannah Lee', '9654321098', 20, 102, 'hannah.lee@example.com', 'pass'),
  ('Ian Somerhalder', '9543210987', 24, 106, 'ian.s@example.com', 'fail'),
  ('Jenna Ortega', '9432109876', 21, 101, 'jenna.ortega@example.com', 'grace');

update college set student_count = student_count + 1 where student_id = 6


select * from college where student_id = 6

create or replace function increment_student_count()
RETURNS Trigger as $$
BEGIN
		update college set student_count = student_count + 1 where id = New.college_id;
		return New;
END;
$$ language plpgsql;

create trigger increment_student_trigger
After insert on student
for each row
execute function increment_student_count()

select * from college where student_id = 6

select * from student

--------1st trigger--------

CREATE OR REPLACE FUNCTION fn_student_insert_logic()
RETURNS TRIGGER AS $$
BEGIN
    -- 1,2,3. Modify college name based on age group
    IF NEW.age < 18 THEN
        UPDATE college_1 SET name = name || ' Minor' WHERE id = NEW.college_id;
    ELSIF NEW.age BETWEEN 18 AND 25 THEN
        UPDATE college_1 SET name = name || ' Adult' WHERE id = NEW.college_id;
    ELSE
        UPDATE college_1 SET name = name || ' Senior' WHERE id = NEW.college_id;
    END IF;

    -- 4. If student passed, increase count
	
    IF NEW.status = 'pass' THEN
        UPDATE college_1 SET student_count = student_count + 1 WHERE id = NEW.college_id;
		
    -- 5. Else add "Review" to name
    ELSE
        UPDATE college_1 SET name = name || ' Review' WHERE id = NEW.college_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_student_insert_logic
AFTER INSERT ON student
FOR EACH ROW
EXECUTE FUNCTION fn_student_insert_logic();

-------2nd trigger-----
-------Purpose: Validate and auto-format mobile number-----------

CREATE OR REPLACE FUNCTION fn_student_mobile_check()
RETURNS TRIGGER AS $$
BEGIN
    -- 1. Trim mobile number
    NEW.mob := TRIM(NEW.mob);

    -- 2. If not 10 digits, raise error
    IF LENGTH(NEW.mob) <> 10 THEN
        RAISE EXCEPTION 'Mobile number must be exactly 10 digits';
    END IF;

    -- 3. Disallow mobile numbers starting with 0
    IF LEFT(NEW.mob, 1) = '0' THEN
        RAISE EXCEPTION 'Mobile number cannot start with 0';
    END IF;

    -- 4. If mobile already exists, raise error
    IF EXISTS (SELECT 1 FROM student WHERE mob = NEW.mob) THEN
        RAISE EXCEPTION 'Duplicate mobile number not allowed';
    END IF;

    -- 5. Add "+91" country code prefix
    NEW.mob := '+91' || NEW.mob;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_student_mobile_check
BEFORE INSERT ON student
FOR EACH ROW
EXECUTE FUNCTION fn_student_mobile_check();

------3rd trigger------
------Purpose: Validate college and log new entries------

CREATE OR REPLACE FUNCTION fn_college_check_and_log()
RETURNS TRIGGER AS $$
BEGIN
    -- 1. Check if college exists
    IF NOT EXISTS (SELECT 1 FROM college_1 WHERE id = NEW.college_id) THEN
        RAISE EXCEPTION 'College ID % does not exist', NEW.college_id;
    END IF;

    -- 2. Check if college is active (assuming "active" column exists)
    IF EXISTS (SELECT 1 FROM college_1 WHERE id = NEW.college_id AND status = 'inactive') THEN
        RAISE EXCEPTION 'Cannot insert into inactive college';
    END IF;

    -- 3. Log to another table (create if needed)
    INSERT INTO student_log(name, college_id, status, inserted_on)
    VALUES (NEW.name, NEW.college_id, NEW.status, NOW());

    -- 4. If age > 30, raise notice
    IF NEW.age > 30 THEN
        RAISE NOTICE 'Student age is over 30';
    END IF;

    -- 5. If status is 'fail', update college_1 note column
    IF NEW.status = 'fail' THEN
        UPDATE college_1 SET note = 'Recently failed student added' WHERE id = NEW.college_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_college_check_and_log
BEFORE INSERT ON student
FOR EACH ROW
EXECUTE FUNCTION fn_college_check_and_log();

------4th trigger-------
------Purpose: Format student fields and apply default values--------

CREATE OR REPLACE FUNCTION fn_format_and_defaults()
RETURNS TRIGGER AS $$
BEGIN
    -- 1. Make name proper case
    NEW.name := INITCAP(TRIM(NEW.name));

    -- 2. Lowercase email
    NEW.email := LOWER(TRIM(NEW.email));

    -- 3. Set default status if null
    IF NEW.status IS NULL THEN
        NEW.status := 'pending';
    END IF;

    -- 4. Set default age to 18 if NULL
    IF NEW.age IS NULL THEN
        NEW.age := 18;
    END IF;

    -- 5. If email has "test", raise error
    IF NEW.email ILIKE '%test%' THEN
        RAISE EXCEPTION 'Test emails are not allowed';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_format_and_defaults
BEFORE INSERT ON student
FOR EACH ROW
EXECUTE FUNCTION fn_format_and_defaults();

------5th trigger----
------Purpose: Prevent over-enrollment and auto-capacity labeling----

CREATE OR REPLACE FUNCTION fn_college_capacity_control()
RETURNS TRIGGER AS $$
DECLARE
    curr_count INT;
BEGIN
    -- 1. Get current student count
    SELECT student_count INTO curr_count FROM college_1 WHERE id = NEW.college_id;

    -- 2. Raise error if over 1000
    IF curr_count >= 1000 THEN
        RAISE EXCEPTION 'College has reached maximum student capacity.';
    END IF;

    -- 3. If over 500, add tag "Crowded"
    IF curr_count >= 500 THEN
        UPDATE college_1 SET name = name || ' Crowded' WHERE id = NEW.college_id;
    END IF;

    -- 4. If under 100, add tag "Fresh"
    IF curr_count < 100 THEN
        UPDATE college_1 SET name = name || ' Fresh' WHERE id = NEW.college_id;
    END IF;

    -- 5. Increment student count
    UPDATE college_1 SET student_count = student_count + 1 WHERE id = NEW.college_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_college_capacity_control
AFTER INSERT ON student
FOR EACH ROW
EXECUTE FUNCTION fn_college_capacity_control();


