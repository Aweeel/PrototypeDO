-- PrototypeDO Database Schema - MySQL 8.0+
-- Discipline Office Management System
-- Recreates the database from scratch; existing data in this database is removed.

SET FOREIGN_KEY_CHECKS = 0;

DROP DATABASE IF EXISTS PrototypeDO_DB;
CREATE DATABASE IF NOT EXISTS PrototypeDO_DB CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE PrototypeDO_DB;

CREATE TABLE system_settings (
    setting_id INT AUTO_INCREMENT PRIMARY KEY,
    setting_key VARCHAR(100) UNIQUE NOT NULL,
    setting_value LONGTEXT NULL,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
INSERT INTO system_settings (setting_key, setting_value) VALUES
('maintenance_mode', 'disabled'),
('global_banner_enabled', 'disabled'),
('global_banner_text', ''),
('archive_after_days', '30'),
('archived_case_retention_days', '365'),
('audit_log_retention_days', '730'),
('escalation_minor_count', '3'),
-- Academic term defaults cover the 2026 sample cases and related workflows.
('sy_start_date', '2026-01-01'),
('sy_end_date', '2026-12-31'),
('first_semester_start', '2026-01-01'),
('first_semester_end', '2026-06-30'),
('second_semester_start', '2026-07-01'),
('second_semester_end', '2026-12-31');
CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(50) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    full_name VARCHAR(100) NOT NULL,
    role_id VARCHAR(20) NULL,
    manager_id VARCHAR(20) NULL,
    security_id VARCHAR(20) NULL,
    teacher_id VARCHAR(20) NULL CHECK (teacher_id IS NULL OR teacher_id REGEXP '^01000[0-9]{6}$'),
    do_id VARCHAR(20) NULL CHECK (do_id IS NULL OR do_id REGEXP '^03000[0-9]{6}$'),
    teacher_subrole VARCHAR(30) NULL CHECK (teacher_subrole IS NULL OR teacher_subrole = 'department_head'),
    program VARCHAR(50) NULL CHECK (program IS NULL OR program IN ('Information Technology', 'Tourism Management', 'Criminal Justice Education', 'Hospitality Management', 'Business & Management', 'Arts & Sciences', 'Computer Engineering', 'STEM', 'ABM', 'HUMSS')),
    role VARCHAR(20) NOT NULL CHECK (role IN ('system_manager', 'discipline_office', 'teacher', 'security', 'student')),
    contact_number VARCHAR(20),
    is_active TINYINT(1) DEFAULT 1,
    is_archived TINYINT(1) NOT NULL DEFAULT 0,
    last_login DATETIME,
    active_session_id VARCHAR(128) NULL,
    remember_token VARCHAR(64) NULL,
    remember_token_expiry DATETIME NULL,
    terms_accepted_version INT DEFAULT 0,
    terms_accepted_date DATETIME NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    -- department heads must have a program; non-heads/other roles must not
    CONSTRAINT chk_department_head_program CHECK (
        (teacher_subrole = 'department_head' AND program IS NOT NULL)
        OR (teacher_subrole IS NULL AND program IS NULL)
    )
);
-- ============================================
-- 2. STUDENTS TABLE (Extended student info)
-- ============================================
CREATE TABLE students (
    student_id VARCHAR(20) PRIMARY KEY,
    user_id INT NULL UNIQUE,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    middle_name VARCHAR(50),
    grade_year VARCHAR(20) NOT NULL,
    track_course VARCHAR(100),
    section VARCHAR(50),
    student_type VARCHAR(20) CHECK (student_type IN ('SHS', 'College')),
    status VARCHAR(20) DEFAULT 'Good Standing' CHECK (status IN ('Good Standing', 'On Watch', 'On Probation')),
    total_offenses INT DEFAULT 0,
    major_offenses INT DEFAULT 0,
    minor_offenses INT DEFAULT 0,
    last_incident_date DATE,
    guardian_name VARCHAR(100),
    guardian_contact VARCHAR(20),
    is_archived TINYINT(1) NOT NULL DEFAULT 0,
    archived_at DATETIME NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT chk_students_student_id CHECK (student_id REGEXP '^[0-9]{11}$'),
    CONSTRAINT fk_students_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE SET NULL
);
-- ============================================
-- 3. OFFENSE TYPES TABLE (Catalog based on handbook)
-- ============================================
CREATE TABLE offense_types (
    offense_id INT AUTO_INCREMENT PRIMARY KEY,
    offense_name VARCHAR(100) NOT NULL,
    category VARCHAR(20) NOT NULL CHECK (category IN ('Major', 'Minor')),
    description VARCHAR(500),
    is_active TINYINT(1) DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
-- ============================================
-- 4. CASES TABLE (Main discipline cases)
-- ============================================
CREATE TABLE cases (
    case_id VARCHAR(20) PRIMARY KEY,
    student_id VARCHAR(20) NOT NULL,
    offense_id INT NULL,
    case_type VARCHAR(100) NOT NULL,
    severity VARCHAR(20) NOT NULL CHECK (severity IN ('Major', 'Minor')),
    offense_category VARCHAR(50) NULL,
    status VARCHAR(50) DEFAULT 'Pending' CHECK (status IN ('Pending', 'On Going', 'Resolved', 'Dismissed', 'Recorded', 'Unrecorded')),
    date_reported DATE NOT NULL DEFAULT (CURRENT_DATE),
    time_reported TIME,
    location VARCHAR(200),
    reported_by INT NULL,
    assigned_to INT NULL,
    description LONGTEXT,
    witnesses VARCHAR(500),
    action_taken VARCHAR(500),
    notes LONGTEXT,
    attachments LONGTEXT,
    next_hearing_date DATETIME,
    resolved_date DATE NULL,
    minor_escalation_seen TINYINT(1) NOT NULL DEFAULT 0,
    is_archived TINYINT(1) DEFAULT 0,
    manually_restored TINYINT(1) DEFAULT 0,
    archived_at DATETIME,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT chk_cases_student_id CHECK (student_id REGEXP '^[0-9]{11}$'),
    CONSTRAINT fk_cases_student FOREIGN KEY (student_id) REFERENCES students(student_id),
    CONSTRAINT fk_cases_offense FOREIGN KEY (offense_id) REFERENCES offense_types(offense_id),
    CONSTRAINT fk_cases_reported_by FOREIGN KEY (reported_by) REFERENCES users(user_id),
    CONSTRAINT fk_cases_assigned_to FOREIGN KEY (assigned_to) REFERENCES users(user_id)
);
-- ============================================
-- 5. SANCTIONS TABLE (Corrective actions)
-- ============================================
CREATE TABLE sanctions (
    sanction_id INT AUTO_INCREMENT PRIMARY KEY,
    sanction_name VARCHAR(200) NOT NULL,
    severity_level INT NOT NULL CHECK (severity_level BETWEEN 1 AND 5),
    description VARCHAR(500),
    requires_schedule TINYINT(1) DEFAULT 0,
    is_active TINYINT(1) DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
-- ============================================
-- 6. CASE_SANCTIONS TABLE (Link cases to sanctions)
-- ============================================
CREATE TABLE case_sanctions (
    case_sanction_id INT AUTO_INCREMENT PRIMARY KEY,
    case_id VARCHAR(20),
    sanction_id INT,
    applied_date DATE DEFAULT (CURRENT_DATE),
    duration_days INT NULL,
    duration_extra_hours INT NOT NULL DEFAULT 0,
    is_completed TINYINT(1) DEFAULT 0,
    completion_date DATE,
    notes VARCHAR(500),
    scheduled_date DATE NULL,
    scheduled_time TIME NULL,
    scheduled_end_time TIME NULL,
    schedule_notes VARCHAR(500),
    deadline DATETIME NULL,
    original_duration_days INT NULL,
    days_extended INT DEFAULT 0,
    extension_count INT DEFAULT 0,
    extension_notes LONGTEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_case_sanctions_case FOREIGN KEY (case_id) REFERENCES cases(case_id),
    CONSTRAINT fk_case_sanctions_sanction FOREIGN KEY (sanction_id) REFERENCES sanctions(sanction_id)
);
-- ============================================
-- 6.5. CASE_CHECKINS TABLE (Check-in/Check-out tracking for time-based sanctions)
-- ============================================
CREATE TABLE case_checkins (
    checkin_id INT AUTO_INCREMENT PRIMARY KEY,
    case_sanction_id INT NOT NULL,
    day_number INT NOT NULL,
    check_in_time DATETIME NULL,
    check_out_time DATETIME NULL,
    check_in_date DATE NOT NULL DEFAULT (CURRENT_DATE),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_case_checkins_sanction FOREIGN KEY (case_sanction_id) REFERENCES case_sanctions(case_sanction_id)
);
-- ============================================
-- 6.6. COMMUNITY_SERVICE_SUBMISSIONS TABLE
-- ============================================
CREATE TABLE community_service_submissions (
    submission_id INT AUTO_INCREMENT PRIMARY KEY,
    case_id VARCHAR(20) NOT NULL,
    case_sanction_id INT NOT NULL,
    student_id VARCHAR(20) NOT NULL,
    uploaded_by INT NULL,
    file_name VARCHAR(255) NOT NULL,
    original_file_name VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    file_size_bytes BIGINT NULL,
    mime_type VARCHAR(120) NULL,
    remarks VARCHAR(1000) NULL,
    review_status VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (review_status IN ('pending', 'approved', 'rejected')),
    review_notes VARCHAR(1000) NULL,
    reviewed_by INT NULL,
    reviewed_at DATETIME NULL,
    is_seen_by_do TINYINT(1) NOT NULL DEFAULT 0,
    seen_by_do_at DATETIME NULL,
    seen_by_do_user_id INT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_submissions_student_id CHECK (student_id REGEXP '^[0-9]{11}$'),
    CONSTRAINT fk_submissions_case FOREIGN KEY (case_id) REFERENCES cases(case_id),
    CONSTRAINT fk_submissions_sanction FOREIGN KEY (case_sanction_id) REFERENCES case_sanctions(case_sanction_id),
    CONSTRAINT fk_submissions_student FOREIGN KEY (student_id) REFERENCES students(student_id),
    CONSTRAINT fk_submissions_uploaded_by FOREIGN KEY (uploaded_by) REFERENCES users(user_id),
    CONSTRAINT fk_submissions_reviewed_by FOREIGN KEY (reviewed_by) REFERENCES users(user_id),
    CONSTRAINT fk_submissions_seen_by FOREIGN KEY (seen_by_do_user_id) REFERENCES users(user_id)
);
-- ============================================
-- 7. CASE_HISTORY TABLE (Track all changes)
-- ============================================
CREATE TABLE case_history (
    history_id INT AUTO_INCREMENT PRIMARY KEY,
    case_id VARCHAR(20),
    changed_by INT NULL,
    action VARCHAR(50) NOT NULL,
    old_value LONGTEXT,
    new_value LONGTEXT,
    notes VARCHAR(500),
    timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_case_history_case FOREIGN KEY (case_id) REFERENCES cases(case_id),
    CONSTRAINT fk_case_history_changed_by FOREIGN KEY (changed_by) REFERENCES users(user_id)
);
-- ============================================
-- 8. LOST_FOUND_ITEMS TABLE
-- ============================================
CREATE TABLE lost_found_items (
    item_id VARCHAR(20) PRIMARY KEY,
    item_name VARCHAR(200) NOT NULL,
    category VARCHAR(50) NOT NULL,
    description LONGTEXT,
    found_location VARCHAR(200) NOT NULL,
    date_found DATE NOT NULL DEFAULT (CURRENT_DATE),
    time_found TIME,
    finder_name VARCHAR(100),
    finder_student_id VARCHAR(20) NULL,
    status VARCHAR(20) DEFAULT 'Unclaimed' CHECK (status IN ('Unclaimed', 'Claimed')),
    claimer_name VARCHAR(100),
    claimer_student_id VARCHAR(20) NULL,
    date_claimed DATE,
    image_path VARCHAR(500),
    is_archived TINYINT(1) DEFAULT 0,
    archived_at DATETIME,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT chk_lost_found_finder_student_id CHECK (finder_student_id IS NULL OR finder_student_id REGEXP '^[0-9]{11}$'),
    CONSTRAINT chk_lost_found_claimer_student_id CHECK (claimer_student_id IS NULL OR claimer_student_id REGEXP '^[0-9]{11}$'),
    CONSTRAINT fk_lost_found_finder FOREIGN KEY (finder_student_id) REFERENCES students(student_id),
    CONSTRAINT fk_lost_found_claimer FOREIGN KEY (claimer_student_id) REFERENCES students(student_id)
);
-- ============================================
-- 8.1 LOST_FOUND_CATEGORIES TABLE
-- ============================================
CREATE TABLE lost_found_categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL UNIQUE,
    description VARCHAR(500),
    is_active TINYINT(1) DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
-- Insert default categories
INSERT INTO lost_found_categories (category_name, description) VALUES
('Electronics', 'Electronic devices, gadgets, phones, headphones, and tech accessories'),
('Books', 'Textbooks, notebooks, and reading materials'),
('Bags', 'Backpacks, lunch boxes, and bag-type containers'),
('Accessories', 'Belts, scarves, watches, hand sanitizer, and other personal accessories'),
('Clothing', 'Uniforms, jackets, shoes, caps, and apparel'),
('ID/Documents', 'School IDs, documents, and important papers'),
('Keys', 'House keys, locker keys, and car keys'),
('Sports Equipment', 'Sports gear, medals, balls, and athletic equipment'),
('Personal Items', 'Wallets, personal belongings, and miscellaneous personal effects'),
('School Supplies', 'Pens, folders, pencils, and stationery'),
('Others', 'Miscellaneous items not fitting other categories');
-- ============================================
-- 9. NOTIFICATIONS TABLE
-- ============================================
CREATE TABLE notifications (
    notification_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT,
    title VARCHAR(200) NOT NULL,
    message LONGTEXT NOT NULL,
    type VARCHAR(50) NOT NULL,
    related_id VARCHAR(255),
    is_read TINYINT(1) DEFAULT 0,
    read_at DATETIME,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_notifications_user FOREIGN KEY (user_id) REFERENCES users(user_id)
);
-- ============================================
-- 10. REPORTS TABLE (Generated reports history)
-- ============================================
CREATE TABLE reports (
    report_id INT AUTO_INCREMENT PRIMARY KEY,
    report_name VARCHAR(200) NOT NULL,
    report_type VARCHAR(50) NOT NULL,
    format VARCHAR(10) NOT NULL CHECK (format IN ('PDF', 'Excel', 'CSV')),
    file_path VARCHAR(500),
    generated_by INT NULL,
    date_generated DATETIME DEFAULT CURRENT_TIMESTAMP,
    parameters LONGTEXT,
    file_size_kb INT,
    CONSTRAINT fk_reports_generated_by FOREIGN KEY (generated_by) REFERENCES users(user_id)
);
-- ============================================
-- 11. CALENDAR_EVENTS TABLE
-- ============================================
CREATE TABLE calendar_events (
    event_id INT AUTO_INCREMENT PRIMARY KEY,
    event_name VARCHAR(200) NOT NULL,
    event_date DATE NOT NULL,
    event_time TIME,
    event_end_time TIME NULL,
    category VARCHAR(50) NOT NULL CHECK (category IN ('Meeting', 'Conference', 'Deadline', 'Hearing', 'Holiday', 'Other')),
    description LONGTEXT,
    location VARCHAR(200),
    created_by INT NULL,
    target_user_id INT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_calendar_created_by FOREIGN KEY (created_by) REFERENCES users(user_id),
    CONSTRAINT fk_calendar_target_user FOREIGN KEY (target_user_id) REFERENCES users(user_id)
);

CREATE TABLE calendar_event_rsvps (
    rsvp_id INT AUTO_INCREMENT PRIMARY KEY,
    event_id INT NOT NULL,
    user_id INT NOT NULL,
    response VARCHAR(20) NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_calendar_event_rsvp (event_id, user_id),
    CONSTRAINT fk_calendar_rsvp_event FOREIGN KEY (event_id) REFERENCES calendar_events(event_id) ON DELETE CASCADE,
    CONSTRAINT fk_calendar_rsvp_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);
-- ============================================
-- 12. HANDBOOK_SECTIONS TABLE (For editing)
-- ============================================
CREATE TABLE handbook_sections (
    section_id INT AUTO_INCREMENT PRIMARY KEY,
    section_title VARCHAR(200) NOT NULL,
    section_order INT NOT NULL,
    content LONGTEXT NOT NULL,
    last_edited_by INT NULL,
    last_edited_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_handbook_last_edited_by FOREIGN KEY (last_edited_by) REFERENCES users(user_id)
);
-- ============================================
-- 13. WATCH_LIST TABLE (Students to monitor)
-- ============================================
CREATE TABLE watch_list (
    watch_id INT AUTO_INCREMENT PRIMARY KEY,
    student_id VARCHAR(20),
    reason VARCHAR(500) NOT NULL,
    added_by INT NULL,
    added_date DATE DEFAULT (CURRENT_DATE),
    is_active TINYINT(1) DEFAULT 1,
    removed_date DATE,
    removed_by INT NULL,
    notes LONGTEXT,
    CONSTRAINT chk_watch_list_student_id CHECK (student_id IS NULL OR student_id REGEXP '^[0-9]{11}$'),
    CONSTRAINT fk_watch_list_student FOREIGN KEY (student_id) REFERENCES students(student_id),
    CONSTRAINT fk_watch_list_added_by FOREIGN KEY (added_by) REFERENCES users(user_id),
    CONSTRAINT fk_watch_list_removed_by FOREIGN KEY (removed_by) REFERENCES users(user_id)
);
-- ============================================
-- 14. AUDIT_LOG TABLE (System activity tracking)
-- ============================================
CREATE TABLE audit_log (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NULL,
    action VARCHAR(100) NOT NULL,
    table_name VARCHAR(50),
    record_id VARCHAR(50),
    old_values LONGTEXT,
    new_values LONGTEXT,
    ip_address VARCHAR(50),
    user_agent VARCHAR(500),
    timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_audit_log_user FOREIGN KEY (user_id) REFERENCES users(user_id)
);
-- ============================================
-- INDEXES for Performance
-- ============================================
CREATE INDEX idx_cases_student ON cases(student_id);
CREATE INDEX idx_cases_status ON cases(status);
CREATE INDEX idx_cases_severity ON cases(severity);
CREATE INDEX idx_cases_date ON cases(date_reported);
CREATE INDEX idx_cases_archived ON cases(is_archived);
CREATE INDEX idx_students_status ON students(status);
CREATE INDEX idx_notifications_user ON notifications(user_id, is_read);
CREATE INDEX idx_audit_user ON audit_log(user_id);
CREATE INDEX idx_lost_found_status ON lost_found_items(status);
CREATE INDEX idx_case_sanctions_case ON case_sanctions(case_id);
CREATE UNIQUE INDEX ux_users_teacher_id ON users(teacher_id);
CREATE UNIQUE INDEX ux_users_do_id ON users(do_id);
CREATE UNIQUE INDEX ux_users_department_head_program ON users(program);
-- ============================================
-- TRIGGERS for Data Integrity
-- ============================================
-- Enforce sanction requirement for resolved cases. Major cases may become On Going after a hearing is scheduled.
-- Note: Only enforced on UPDATE to allow initial schema data load. Application layer validates on INSERT.
DELIMITER $$

CREATE TRIGGER trg_enforce_sanction_on_active_case
BEFORE UPDATE ON cases
FOR EACH ROW
BEGIN
    IF NEW.status = 'Resolved'
       AND NOT EXISTS (SELECT 1 FROM case_sanctions WHERE case_id = NEW.case_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot mark a case as Resolved without an applied sanction.';
    END IF;
    IF NEW.status = 'On Going'
       AND NOT EXISTS (SELECT 1 FROM case_sanctions WHERE case_id = NEW.case_id)
       AND NOT (
           NEW.severity = 'Major'
           AND EXISTS (
               SELECT 1
               FROM calendar_events
               WHERE category = 'Hearing'
                 AND event_name LIKE CONCAT('%Case ', NEW.case_id, '%')
           )
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot mark a case as On Going without an applied sanction or a scheduled hearing.';
    END IF;
END$$
-- Auto-set preset deadline for corrective reinforcement sanctions when missing.
-- Formula: applied_date + duration_days + 7 grace days, set to end-of-day (23:59:59).
CREATE TRIGGER trg_case_sanctions_autoset_corrective_deadline_insert
BEFORE INSERT ON case_sanctions
FOR EACH ROW
BEGIN
    IF NEW.deadline IS NULL
       AND COALESCE(NEW.duration_days, 0) > 0
       AND EXISTS (
           SELECT 1 FROM sanctions
           WHERE sanction_id = NEW.sanction_id
             AND LOWER(sanction_name) LIKE '%corrective reinforcement%'
       ) THEN
        SET NEW.deadline = TIMESTAMP(
            DATE_ADD(COALESCE(NEW.applied_date, CURRENT_DATE), INTERVAL (COALESCE(NEW.duration_days, 0) + 7) DAY),
            '23:59:59'
        );
    END IF;
END$$

CREATE TRIGGER trg_case_sanctions_autoset_corrective_deadline_update
BEFORE UPDATE ON case_sanctions
FOR EACH ROW
BEGIN
    IF NEW.deadline IS NULL
       AND COALESCE(NEW.duration_days, 0) > 0
       AND EXISTS (
           SELECT 1 FROM sanctions
           WHERE sanction_id = NEW.sanction_id
             AND LOWER(sanction_name) LIKE '%corrective reinforcement%'
       ) THEN
        SET NEW.deadline = TIMESTAMP(
            DATE_ADD(COALESCE(NEW.applied_date, CURRENT_DATE), INTERVAL (COALESCE(NEW.duration_days, 0) + 7) DAY),
            '23:59:59'
        );
    END IF;
END$$

DELIMITER ;
-- ============================================
-- INSERT DEFAULT USERS
-- ============================================
INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, role, contact_number)
VALUES 
('admin', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 
 'admin@sti.edu', 'System Administrator', NULL, NULL, 'system_manager', '09123456789'),
('do_staff', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 
 'do@sti.edu', 'John Doe', NULL, '03000000001', 'discipline_office', '09187654321'),
('teacher', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 
 'teacher1@sti.edu', 'Maria Santos', '01000000001', NULL, 'teacher', '09171234567'),
('security', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 
 'security1@sti.edu', 'Carlos Dela Cruz', NULL, NULL, 'security', '09184561234'),
('student', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 
 'student1@sti.edu', 'Alex Reyes', NULL, NULL, 'student', '09193456781');

-- ============================================
-- INSERT ADDITIONAL STAFF (2 DO, 4 Security, 4 Teachers)
-- ============================================
-- Default password for all staff: 'password'
INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, role, contact_number)
VALUES 
-- Discipline Office Staff (2 additional)
('sanvictores.discipline@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'sanvictores.discipline@sti.edu', 'Maria Bianca Sanvictores', NULL, '03000000002', 'discipline_office', '09189876543'),
('Balneg.discipline@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'balneg.discipline@sti.edu', 'Angelica Balneg', NULL, '03000000003', 'discipline_office', '09186543210'),
-- Security Staff (4)
('santos.security1@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'santos.security1@sti.edu', 'Robert Santos', NULL, NULL, 'security', '09184567891'),
('cruz.security2@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'cruz.security2@sti.edu', 'Fernando Cruz', NULL, NULL, 'security', '09184567892'),
('diaz.security3@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'diaz.security3@sti.edu', 'Eduardo Diaz', NULL, NULL, 'security', '09184567893'),
('herrera.security4@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'herrera.security4@sti.edu', 'Manuel Herrera', NULL, NULL, 'security', '09184567894'),
-- Teachers (4)
('garcia.teacher@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'garcia.teacher@sti.edu', 'Lisa Garcia', '01000000002', NULL, 'teacher', '09173334567'),
('morales.teacher@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'morales.teacher@sti.edu', 'Vincent Morales', '01000000003', NULL, 'teacher', '09173334568'),
('gutierrez.teacher@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'gutierrez.teacher@sti.edu', 'Rachel Gutierrez', '01000000004', NULL, 'teacher', '09173334569'),
('lopez.teacher@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'lopez.teacher@sti.edu', 'Francisco Lopez', '01000000005', NULL, 'teacher', '09173334570');

-- ============================================
-- INSERT STUDENT USER ACCOUNTS (Auto-generated emails)
-- ============================================
INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, role, contact_number, is_active)
VALUES 
-- SHS Students
('delacruz.000001@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'delacruz.000001@sti.edu', 'Juan Santos Dela Cruz', NULL, NULL, 'student', '09171234001', 1),
('garcia.000002@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'garcia.000002@sti.edu', 'Maria Reyes Garcia', NULL, NULL, 'student', '09171234002', 1),
('santos.000003@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'santos.000003@sti.edu', 'Pedro Lopez Santos', NULL, NULL, 'student', '09171234003', 1),
('reyes.000004@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'reyes.000004@sti.edu', 'Ana Cruz Reyes', NULL, NULL, 'student', '09171234004', 1),
('mendoza.000005@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'mendoza.000005@sti.edu', 'Carlos Torres Mendoza', NULL, NULL, 'student', '09171234005', 1),
('ramos.000006@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'ramos.000006@sti.edu', 'Sofia Diaz Ramos', NULL, NULL, 'student', '09171234006', 1),
('torres.000007@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'torres.000007@sti.edu', 'Miguel Morales Torres', NULL, NULL, 'student', '09171234007', 1),
('cruz.000008@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'cruz.000008@sti.edu', 'Isabella Fernandez Cruz', NULL, NULL, 'student', '09171234008', 1),
('fernandez.000009@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'fernandez.000009@sti.edu', 'Luis Diaz Fernandez', NULL, NULL, 'student', '09171234009', 1),
('diaz.000010@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'diaz.000010@sti.edu', 'Carmen Gutierrez Diaz', NULL, NULL, 'student', '09171234010', 1),
('morales.000011@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'morales.000011@sti.edu', 'Diego Herrera Morales', NULL, NULL, 'student', '09171234011', 1),
('gutierrez.000012@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'gutierrez.000012@sti.edu', 'Lucia Jimenez Gutierrez', NULL, NULL, 'student', '09171234012', 1),
('johnson.000013@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'johnson.000013@sti.edu', 'Alex Michael Johnson', NULL, NULL, 'student', '09171234013', 1),
('wilson.000014@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'wilson.000014@sti.edu', 'Emma Rose Wilson', NULL, NULL, 'student', '09171234014', 1),
('lee.000015@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'lee.000015@sti.edu', 'Daniel James Lee', NULL, NULL, 'student', '09171234015', 1),
-- College Students
('villanueva.000016@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'villanueva.000016@sti.edu', 'Marco Santos Villanueva', NULL, NULL, 'student', '09181234001', 1),
('castillo.000017@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'castillo.000017@sti.edu', 'Angela Reyes Castillo', NULL, NULL, 'student', '09181234002', 1),
('herrera.000018@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'herrera.000018@sti.edu', 'Rafael Cruz Herrera', NULL, NULL, 'student', '09181234003', 1),
('jimenez.000019@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'jimenez.000019@sti.edu', 'Gabriela Torres Jimenez', NULL, NULL, 'student', '09181234004', 1),
('navarro.000020@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'navarro.000020@sti.edu', 'Daniel Mendoza Navarro', NULL, NULL, 'student', '09181234005', 1),
('romero.000021@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'romero.000021@sti.edu', 'Valentina Garcia Romero', NULL, NULL, 'student', '09181234006', 1),
('vargas.000022@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'vargas.000022@sti.edu', 'Andres Lopez Vargas', NULL, NULL, 'student', '09181234007', 1),
('flores.000023@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'flores.000023@sti.edu', 'Camila Diaz Flores', NULL, NULL, 'student', '09181234008', 1),
('martinez.000024@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'martinez.000024@sti.edu', 'Sebastian Ramos Martinez', NULL, NULL, 'student', '09181234009', 1),
('gonzalez.000025@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'gonzalez.000025@sti.edu', 'Nicole Morales Gonzalez', NULL, NULL, 'student', '09181234010', 1),
('lopez.000026@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'lopez.000026@sti.edu', 'Adrian Fernandez Lopez', NULL, NULL, 'student', '09181234011', 1),
('perez.000027@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'perez.000027@sti.edu', 'Bianca Gutierrez Perez', NULL, NULL, 'student', '09181234012', 1),
('smith.000028@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'smith.000028@sti.edu', 'James Robert Smith', NULL, NULL, 'student', '09181234013', 1),
('brown.000029@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'brown.000029@sti.edu', 'Sophia Anne Brown', NULL, NULL, 'student', '09181234014', 1),
('wang.000030@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'wang.000030@sti.edu', 'Michael Chen Wang', NULL, NULL, 'student', '09181234015', 1);

-- ============================================
-- INSERT SAMPLE STUDENTS (Linked to user accounts)
-- Student IDs below are explicitly assigned sample values
-- ============================================
INSERT INTO students (student_id, user_id, first_name, last_name, middle_name, grade_year, track_course, section, student_type, status, guardian_name, guardian_contact)
VALUES 
-- SHS Students
('02000000001', (SELECT user_id FROM users WHERE username = 'delacruz.000001@sti.edu'), 'Juan', 'Dela Cruz', 'Santos', '11', 'STEM', 'A', 'SHS', 'Good Standing', 'Maria Dela Cruz', '09171234001'),
('02000000002', (SELECT user_id FROM users WHERE username = 'garcia.000002@sti.edu'), 'Maria', 'Garcia', 'Reyes', '11', 'ABM', 'B', 'SHS', 'Good Standing', 'Jose Garcia', '09171234002'),
('02000000003', (SELECT user_id FROM users WHERE username = 'santos.000003@sti.edu'), 'Pedro', 'Santos', 'Lopez', '12', 'STEM', 'A', 'SHS', 'Good Standing', 'Ana Santos', '09171234003'),
('02000000004', (SELECT user_id FROM users WHERE username = 'reyes.000004@sti.edu'), 'Ana', 'Reyes', 'Cruz', '12', 'HUMSS', 'C', 'SHS', 'Good Standing', 'Carlos Reyes', '09171234004'),
('02000000005', (SELECT user_id FROM users WHERE username = 'mendoza.000005@sti.edu'), 'Carlos', 'Mendoza', 'Torres', '11', 'ABM', 'B', 'SHS', 'Good Standing', 'Linda Mendoza', '09171234005'),
('02000000006', (SELECT user_id FROM users WHERE username = 'ramos.000006@sti.edu'), 'Sofia', 'Ramos', 'Diaz', '11', 'STEM', 'A', 'SHS', 'Good Standing', 'Robert Ramos', '09171234006'),
('02000000007', (SELECT user_id FROM users WHERE username = 'torres.000007@sti.edu'), 'Miguel', 'Torres', 'Morales', '12', 'ABM', 'B', 'SHS', 'Good Standing', 'Isabel Torres', '09171234007'),
('02000000008', (SELECT user_id FROM users WHERE username = 'cruz.000008@sti.edu'), 'Isabella', 'Cruz', 'Fernandez', '12', 'HUMSS', 'C', 'SHS', 'On Watch', 'Fernando Cruz', '09171234008'),
('02000000009', (SELECT user_id FROM users WHERE username = 'fernandez.000009@sti.edu'), 'Luis', 'Fernandez', 'Diaz', '11', 'HUMSS', 'C', 'SHS', 'Good Standing', 'Elena Fernandez', '09171234009'),
('02000000010', (SELECT user_id FROM users WHERE username = 'diaz.000010@sti.edu'), 'Carmen', 'Diaz', 'Gutierrez', '11', 'STEM', 'A', 'SHS', 'Good Standing', 'Ricardo Diaz', '09171234010'),
('02000000011', (SELECT user_id FROM users WHERE username = 'morales.000011@sti.edu'), 'Diego', 'Morales', 'Herrera', '12', 'ABM', 'B', 'SHS', 'Good Standing', 'Patricia Morales', '09171234011'),
('02000000012', (SELECT user_id FROM users WHERE username = 'gutierrez.000012@sti.edu'), 'Lucia', 'Gutierrez', 'Jimenez', '12', 'HUMSS', 'C', 'SHS', 'Good Standing', 'Manuel Gutierrez', '09171234012'),
('02000000013', (SELECT user_id FROM users WHERE username = 'johnson.000013@sti.edu'), 'Alex', 'Johnson', 'Michael', '12', 'STEM', 'A', 'SHS', 'Good Standing', 'Mary Johnson', '09171234013'),
('02000000014', (SELECT user_id FROM users WHERE username = 'wilson.000014@sti.edu'), 'Emma', 'Wilson', 'Rose', '11', 'ABM', 'B', 'SHS', 'Good Standing', 'Sarah Wilson', '09171234014'),
('02000000015', (SELECT user_id FROM users WHERE username = 'lee.000015@sti.edu'), 'Daniel', 'Lee', 'James', '12', 'HUMSS', 'C', 'SHS', 'Good Standing', 'Lisa Lee', '09171234015'),
-- College Students
('02000000016', (SELECT user_id FROM users WHERE username = 'villanueva.000016@sti.edu'), 'Marco', 'Villanueva', 'Santos', '1st Year', 'BSIT', 'IT-101', 'College', 'Good Standing', 'Rosa Villanueva', '09181234001'),
('02000000017', (SELECT user_id FROM users WHERE username = 'castillo.000017@sti.edu'), 'Angela', 'Castillo', 'Reyes', '2nd Year', 'BSIT', 'IT-201', 'College', 'Good Standing', 'Antonio Castillo', '09181234002'),
('02000000018', (SELECT user_id FROM users WHERE username = 'herrera.000018@sti.edu'), 'Rafael', 'Herrera', 'Cruz', '3rd Year', 'BSIT', 'IT-301', 'College', 'Good Standing', 'Gloria Herrera', '09181234003'),
('02000000019', (SELECT user_id FROM users WHERE username = 'jimenez.000019@sti.edu'), 'Gabriela', 'Jimenez', 'Torres', '4th Year', 'BSIT', 'IT-401', 'College', 'Good Standing', 'Alberto Jimenez', '09181234004'),
('02000000020', (SELECT user_id FROM users WHERE username = 'navarro.000020@sti.edu'), 'Daniel', 'Navarro', 'Mendoza', '1st Year', 'BSA', 'BA-101', 'College', 'Good Standing', 'Teresa Navarro', '09181234005'),
('02000000021', (SELECT user_id FROM users WHERE username = 'romero.000021@sti.edu'), 'Valentina', 'Romero', 'Garcia', '2nd Year', 'BSA', 'BA-201', 'College', 'Good Standing', 'Francisco Romero', '09181234006'),
('02000000022', (SELECT user_id FROM users WHERE username = 'vargas.000022@sti.edu'), 'Andres', 'Vargas', 'Lopez', '3rd Year', 'BSA', 'BA-301', 'College', 'On Watch', 'Carmen Vargas', '09181234007'),
('02000000023', (SELECT user_id FROM users WHERE username = 'flores.000023@sti.edu'), 'Camila', 'Flores', 'Diaz', '4th Year', 'BSA', 'BA-401', 'College', 'Good Standing', 'Eduardo Flores', '09181234008'),
('02000000024', (SELECT user_id FROM users WHERE username = 'martinez.000024@sti.edu'), 'Sebastian', 'Martinez', 'Ramos', '1st Year', 'BSCS', 'CS-101', 'College', 'Good Standing', 'Laura Martinez', '09181234009'),
('02000000025', (SELECT user_id FROM users WHERE username = 'gonzalez.000025@sti.edu'), 'Nicole', 'Gonzalez', 'Morales', '2nd Year', 'BSCS', 'CS-201', 'College', 'Good Standing', 'Jorge Gonzalez', '09181234010'),
('02000000026', (SELECT user_id FROM users WHERE username = 'lopez.000026@sti.edu'), 'Adrian', 'Lopez', 'Fernandez', '3rd Year', 'BSCS', 'CS-301', 'College', 'Good Standing', 'Silvia Lopez', '09181234011'),
('02000000027', (SELECT user_id FROM users WHERE username = 'perez.000027@sti.edu'), 'Bianca', 'Perez', 'Gutierrez', '4th Year', 'BSCS', 'CS-401', 'College', 'Good Standing', 'Ramon Perez', '09181234012'),
('02000000028', (SELECT user_id FROM users WHERE username = 'smith.000028@sti.edu'), 'James', 'Smith', 'Robert', '2nd Year', 'BSIT', 'IT-201', 'College', 'Good Standing', 'John Smith', '09181234013'),
('02000000029', (SELECT user_id FROM users WHERE username = 'brown.000029@sti.edu'), 'Sophia', 'Brown', 'Anne', '11', 'STEM', 'A', 'SHS', 'Good Standing', 'Robert Brown', '09181234014'),
('02000000030', (SELECT user_id FROM users WHERE username = 'wang.000030@sti.edu'), 'Michael', 'Wang', 'Chen', '3rd Year', 'BSCS', 'CS-301', 'College', 'Good Standing', 'Wei Wang', '09181234015');

-- ============================================
-- INSERT PROGRAM HEADS AND ADDITIONAL COLLEGE STUDENTS
-- ============================================
INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, teacher_subrole, program, role, contact_number, is_active)
VALUES
('it.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'it.head@sti.edu', 'Alicia Rivera', '01000000006', NULL, 'department_head', 'Information Technology', 'teacher', '09170000006', 1),
('business.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'business.head@sti.edu', 'Benjamin Santos', '01000000007', NULL, 'department_head', 'Business & Management', 'teacher', '09170000007', 1),
('hospitality.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'hospitality.head@sti.edu', 'Carla Mendoza', '01000000008', NULL, 'department_head', 'Hospitality Management', 'teacher', '09170000008', 1),
('tourism.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'tourism.head@sti.edu', 'Daniel Reyes', '01000000009', NULL, 'department_head', 'Tourism Management', 'teacher', '09170000009', 1),
('engineering.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'engineering.head@sti.edu', 'Elena Cruz', '01000000010', NULL, 'department_head', 'Computer Engineering', 'teacher', '09170000010', 1),
('arts.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'arts.head@sti.edu', 'Francis Lopez', '01000000011', NULL, 'department_head', 'Arts & Sciences', 'teacher', '09170000011', 1),
('cj.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'cj.head@sti.edu', 'Grace Navarro', '01000000012', NULL, 'department_head', 'Criminal Justice Education', 'teacher', '09170000012', 1),
('stem.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'stem.head@sti.edu', 'Hannah Flores', '01000000019', NULL, 'department_head', 'STEM', 'teacher', '09170000019', 1),
('abm.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'abm.head@sti.edu', 'Isaac Ramos', '01000000020', NULL, 'department_head', 'ABM', 'teacher', '09170000020', 1),
('humss.head@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'humss.head@sti.edu', 'Julia Mercado', '01000000021', NULL, 'department_head', 'HUMSS', 'teacher', '09170000021', 1),
('navarro.000031@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'navarro.000031@sti.edu', 'Luna Navarro', NULL, NULL, NULL, NULL, 'student', '09191234016', 1),
('reyes.000032@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'reyes.000032@sti.edu', 'Marcus Reyes', NULL, NULL, NULL, NULL, 'student', '09191234017', 1),
('bautista.000033@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'bautista.000033@sti.edu', 'Sofia Bautista', NULL, NULL, NULL, NULL, 'student', '09191234018', 1),
('cruz.000034@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'cruz.000034@sti.edu', 'Noah Cruz', NULL, NULL, NULL, NULL, 'student', '09191234019', 1),
('santos.000035@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'santos.000035@sti.edu', 'Ivy Santos', NULL, NULL, NULL, NULL, 'student', '09191234020', 1),
('garcia.000036@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'garcia.000036@sti.edu', 'Mikaela Garcia', NULL, NULL, NULL, NULL, 'student', '09191234021', 1),
('flores.000037@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'flores.000037@sti.edu', 'Adrian Flores', NULL, NULL, NULL, NULL, 'student', '09191234022', 1),
('diaz.000038@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'diaz.000038@sti.edu', 'Paula Diaz', NULL, NULL, NULL, NULL, 'student', '09191234023', 1),
('lim.000039@sti.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'lim.000039@sti.edu', 'Jasper Lim', NULL, NULL, NULL, NULL, 'student', '09191234024', 1);

INSERT INTO students (student_id, user_id, first_name, last_name, middle_name, grade_year, track_course, section, student_type, status, guardian_name, guardian_contact)
VALUES
('02000000031', (SELECT user_id FROM users WHERE username = 'navarro.000031@sti.edu'), 'Luna', 'Navarro', 'Reyes', '1st Year', 'BSA', 'BSA-101', 'College', 'Good Standing', 'Teresa Navarro', '09191234016'),
('02000000032', (SELECT user_id FROM users WHERE username = 'reyes.000032@sti.edu'), 'Marcus', 'Reyes', 'Garcia', '2nd Year', 'BSMA', 'BSMA-201', 'College', 'Good Standing', 'Francisco Reyes', '09191234017'),
('02000000033', (SELECT user_id FROM users WHERE username = 'bautista.000033@sti.edu'), 'Sofia', 'Bautista', 'Cruz', '1st Year', 'BSHM', 'BSHM-101', 'College', 'Good Standing', 'Ramon Bautista', '09191234018'),
('02000000034', (SELECT user_id FROM users WHERE username = 'cruz.000034@sti.edu'), 'Noah', 'Cruz', 'Santos', '2nd Year', 'BSTM', 'BSTM-201', 'College', 'Good Standing', 'Luz Cruz', '09191234019'),
('02000000035', (SELECT user_id FROM users WHERE username = 'santos.000035@sti.edu'), 'Ivy', 'Santos', 'Mendoza', '1st Year', 'BSCpE', 'BSCPE-101', 'College', 'Good Standing', 'Carlo Santos', '09191234020'),
('02000000036', (SELECT user_id FROM users WHERE username = 'garcia.000036@sti.edu'), 'Mikaela', 'Garcia', 'Flores', '1st Year', 'BACOMM', 'BACOMM-101', 'College', 'Good Standing', 'Angela Garcia', '09191234021'),
('02000000037', (SELECT user_id FROM users WHERE username = 'flores.000037@sti.edu'), 'Adrian', 'Flores', 'Lim', '2nd Year', 'BMMA', 'BMMA-201', 'College', 'Good Standing', 'Eduardo Flores', '09191234022'),
('02000000038', (SELECT user_id FROM users WHERE username = 'diaz.000038@sti.edu'), 'Paula', 'Diaz', 'Morales', '1st Year', 'BAPsych', 'BAPSYCH-101', 'College', 'Good Standing', 'Carmen Diaz', '09191234023'),
('02000000039', (SELECT user_id FROM users WHERE username = 'lim.000039@sti.edu'), 'Jasper', 'Lim', 'Torres', '1st Year', 'BSCRIM', 'BSCRIM-101', 'College', 'Good Standing', 'Henry Lim', '09191234024');

-- ============================================
-- INSERT ALPHA TEST ACCOUNTS
-- Each alpha test account has a distinct strong password.
-- Usernames use the requested role abbreviations; emails use a valid STI domain.
-- ============================================
INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, teacher_subrole, program, role, contact_number, is_active)
VALUES
-- System Manager (3)
('test1SA', '$2y$10$F4QgBalAg1GU7Ku1ucMpMO4YMM2lcBYr3YjUO14OcWLIJPlXBOdre', 'test1SA@sti.edu', 'Isabella Rivera', NULL, NULL, NULL, NULL, 'system_manager', '09990000001', 1),
('test2SA', '$2y$10$cJjwLOLeHPJKNDHTDwt50e.7VflC1PyjyEjKzBBlh9uz11TOAayJy', 'test2SA@sti.edu', 'Gabriel Santos', NULL, NULL, NULL, NULL, 'system_manager', '09990000002', 1),
('test3SA', '$2y$10$nk0CJ985N950zyV2uaC40OVf5mYNaApr8.KHT6tVCWHum7WEBmv6S', 'test3SA@sti.edu', 'Mateo Cruz', NULL, NULL, NULL, NULL, 'system_manager', '09990000003', 1),
-- Discipline Office (3)
('test1DO', '$2y$10$PDw3RFdUeggxnfPxyur1o.HtrHQelcLazuZH5bIN1RVb10YMvH1BC', 'test1DO@sti.edu', 'Camille Navarro', NULL, '03000000004', NULL, NULL, 'discipline_office', '09990000004', 1),
('test2DO', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test2DO@sti.edu', 'Alpha Test Discipline Office 2', NULL, '03000000005', NULL, NULL, 'discipline_office', '09990000005', 1),
('test3DO', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/igi', 'test3DO@sti.edu', 'Alpha Test Discipline Office 3', NULL, '03000000006', NULL, NULL, 'discipline_office', '09990000006', 1),
-- Teacher (3)
('test1T', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test1T@sti.edu', 'Alpha Test Teacher 1', '01000000013', NULL, NULL, NULL, 'teacher', '09990000007', 1),
('test2T', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test2T@sti.edu', 'Alpha Test Teacher 2', '01000000014', NULL, NULL, NULL, 'teacher', '09990000008', 1),
('test3T', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test3T@sti.edu', 'Alpha Test Teacher 3', '01000000015', NULL, NULL, NULL, 'teacher', '09990000009', 1),
-- Department Head test accounts are seeded once in the default program/track records above.
-- Security (3)
('test1Sec', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test1Sec@sti.edu', 'Alpha Test Security 1', NULL, NULL, NULL, NULL, 'security', '09990000013', 1),
('test2Sec', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test2Sec@sti.edu', 'Alpha Test Security 2', NULL, NULL, NULL, NULL, 'security', '09990000014', 1),
('test3Sec', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test3Sec@sti.edu', 'Alpha Test Security 3', NULL, NULL, NULL, NULL, 'security', '09990000015', 1),
-- Student (3)
('test1Stu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test1Stu@sti.edu', 'Alpha Test Student 1', NULL, NULL, NULL, NULL, 'student', '09990000016', 1),
('test2Stu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test2Stu@sti.edu', 'Alpha Test Student 2', NULL, NULL, NULL, NULL, 'student', '09990000017', 1),
('test3Stu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'test3Stu@sti.edu', 'Alpha Test Student 3', NULL, NULL, NULL, NULL, 'student', '09990000018', 1);

-- Replace placeholder alpha values with realistic identities and unique credentials.
UPDATE users
SET password_hash = CASE username
    WHEN 'test1SA' THEN '$2y$10$F4QgBalAg1GU7Ku1ucMpMO4YMM2lcBYr3YjUO14OcWLIJPlXBOdre'
    WHEN 'test2SA' THEN '$2y$10$cJjwLOLeHPJKNDHTDwt50e.7VflC1PyjyEjKzBBlh9uz11TOAayJy'
    WHEN 'test3SA' THEN '$2y$10$nk0CJ985N950zyV2uaC40OVf5mYNaApr8.KHT6tVCWHum7WEBmv6S'
    WHEN 'test1DO' THEN '$2y$10$PDw3RFdUeggxnfPxyur1o.HtrHQelcLazuZH5bIN1RVb10YMvH1BC'
    WHEN 'test2DO' THEN '$2y$10$EXaM7d7fxW0l3pY2n9hEcO5Li1HtZUxxDJQ1HOl9CyTa4kCrTub2W'
    WHEN 'test3DO' THEN '$2y$10$6stz.tiWOqIFxk0GYlK9feEFokwLVkRR7NqiZ.fXyZItjMo3xunLe'
    WHEN 'test1T' THEN '$2y$10$Ia3XNoICRtKVza0seD9D5uOOCujazhQRuMvwYPeq6BOgJ1J24lIqe'
    WHEN 'test2T' THEN '$2y$10$.use6sp.DI3VT4AovZW/Q.NaC/5jbCMm9AizVSRkjECNQy2Zl1nse'
    WHEN 'test3T' THEN '$2y$10$iVBfezXHaH/sBOiIPJW6pOP4Jm8A2Ongd4y.3GkElGqrjJeDmJOF.'
    WHEN 'test1Sec' THEN '$2y$10$DvkLJOPOgr5EHX0LJiOwb.ErUBPXwYQtTTFjh4ih0cZnPHkwdjjtK'
    WHEN 'test2Sec' THEN '$2y$10$v8h7h/ZPp4/5CB1Js2pSw.YIQ.Ndl8CmKdIPwZRRMZETl5790jE8G'
    WHEN 'test3Sec' THEN '$2y$10$92Wo5.e9ldBtpaBZM3Ki8eqO9L4gKbjrbGM5vmWTodOTY6/GE7pOa'
    WHEN 'test1Stu' THEN '$2y$10$WJxJNDQcRx8gYrFU96XcAO6nEkRMyAfWW.fksEy7wpv8Kdy0VsrYu'
    WHEN 'test2Stu' THEN '$2y$10$GrLxQzJXp/drqOg0Tu1lE.o1SMYBBewHArl/dN4tXotKEintcy76y'
    WHEN 'test3Stu' THEN '$2y$10$Yr5DU8T2LJ8KmGm9EBedsOQ2kBF7TiOEglM9fF4De2LTNqZN/U.va'
END,
full_name = CASE username
    WHEN 'test1SA' THEN 'Isabella Rivera' WHEN 'test2SA' THEN 'Gabriel Santos' WHEN 'test3SA' THEN 'Mateo Cruz'
    WHEN 'test1DO' THEN 'Camille Navarro' WHEN 'test2DO' THEN 'Nathan Mendoza' WHEN 'test3DO' THEN 'Leah Reyes'
    WHEN 'test1T' THEN 'Althea Garcia' WHEN 'test2T' THEN 'Julian Morales' WHEN 'test3T' THEN 'Nina Lopez'
    WHEN 'test1Sec' THEN 'Marco Bautista' WHEN 'test2Sec' THEN 'Rafael Flores' WHEN 'test3Sec' THEN 'Diego Diaz'
    WHEN 'test1Stu' THEN 'Liam Lim' WHEN 'test2Stu' THEN 'Mia Torres' WHEN 'test3Stu' THEN 'Chloe Ramos'
END
WHERE username IN ('test1SA', 'test2SA', 'test3SA', 'test1DO', 'test2DO', 'test3DO', 'test1T', 'test2T', 'test3T', 'test1Sec', 'test2Sec', 'test3Sec', 'test1Stu', 'test2Stu', 'test3Stu');

INSERT INTO students (student_id, user_id, first_name, last_name, middle_name, grade_year, track_course, section, student_type, status)
VALUES
('02000000040', (SELECT user_id FROM users WHERE username = 'test1Stu'), 'Liam', 'Lim', NULL, '1st Year', 'BSIT', 'ALPHA-1', 'College', 'Good Standing'),
('02000000041', (SELECT user_id FROM users WHERE username = 'test2Stu'), 'Mia', 'Torres', NULL, '1st Year', 'BSIT', 'ALPHA-1', 'College', 'Good Standing'),
('02000000042', (SELECT user_id FROM users WHERE username = 'test3Stu'), 'Chloe', 'Ramos', NULL, '1st Year', 'BSIT', 'ALPHA-1', 'College', 'Good Standing');

-- ============================================
-- INSERT BETA STAFF ACCOUNTS
-- Password for all beta accounts: password
-- ============================================
INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, teacher_subrole, program, role, contact_number, is_active)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 10
)
SELECT
    CONCAT('teacher', LPAD(n, 2, '0'), '@sti.edu'),
    '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi',
    CONCAT('teacher', LPAD(n, 2, '0'), '@sti.edu'),
    CONCAT('Beta Teacher ', LPAD(n, 2, '0')),
    CONCAT('01000', LPAD(91000 + n, 6, '0')),
    NULL, NULL, NULL, 'teacher',
    CONCAT('0917009', LPAD(n, 3, '0')),
    1
FROM beta_numbers;

INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, role, contact_number, is_active)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 5
)
SELECT
    CONCAT('security', LPAD(n, 2, '0'), '@sti.edu'),
    '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi',
    CONCAT('security', LPAD(n, 2, '0'), '@sti.edu'),
    CONCAT('Beta Security ', LPAD(n, 2, '0')),
    NULL, CONCAT('03000', LPAD(93000 + n, 6, '0')), 'security',
    CONCAT('0917007', LPAD(n, 3, '0')), 1
FROM beta_numbers;

INSERT INTO users (username, password_hash, email, full_name, teacher_id, do_id, role, contact_number, is_active)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 5
)
SELECT
    CONCAT('admin', LPAD(n, 2, '0'), '@sti.edu'),
    '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi',
    CONCAT('admin', LPAD(n, 2, '0'), '@sti.edu'),
    CONCAT('Beta System Manager ', LPAD(n, 2, '0')),
    NULL, NULL, 'system_manager',
    CONCAT('0917006', LPAD(n, 3, '0')), 1
FROM beta_numbers;

-- ============================================
-- ADD STUDENT: Gerald Stephen Diel (02000249313)
-- BSCS 4th Year | 2 Major (Category A) + 2 Minor offenses
-- Email format: lastname.<last 6 digits of student ID>@sti.edu
-- Default password: 'password'
-- Case IDs 2026-1T-0280..0283 continue after the last beta case (0279).
-- ============================================

-- 1. User account
INSERT INTO users (username, password_hash, email, full_name, role_id, role, contact_number, is_active)
VALUES (
    'diel.249313@sti.edu',
    '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi',
    'diel.249313@sti.edu',
    'Gerald Stephen Diel',
    '02000249313',
    'student',
    '09191234025',
    1
);

-- 2. Student profile
INSERT INTO students (student_id, user_id, first_name, last_name, middle_name, grade_year, track_course, section, student_type, status, guardian_name, guardian_contact)
VALUES (
    '02000249313',
    (SELECT user_id FROM users WHERE username = 'diel.249313@sti.edu'),
    'Gerald', 'Diel', 'Stephen',
    '4th Year', 'BSCS', 'CS-401', 'College',
    'Good Standing',
    'Guardian of Gerald Diel', '09191234025'   -- placeholder: replace with real guardian info
);

-- 3. Cases (offense_id: 6 = Gambling, 10 = PDA, 16 = Cheating, 13 = Smoking/Vaping)
INSERT INTO cases (case_id, student_id, offense_id, case_type, severity, offense_category, status, date_reported, time_reported, location, reported_by, assigned_to, description, witnesses, action_taken, notes, resolved_date)
VALUES
('2026-1T-0280', '02000249313', 6, 'Gambling', 'Minor', NULL, 'Recorded', '2026-10-05', '12:20:00', 'Student Lounge', 3, 2,
 'Student was seen playing a card game for money with other students during lunch break.',
 'Teacher on duty and classmates', 'Verbal warning issued and cards confiscated', 'First minor offense for this student.', '2026-10-05'),

('2026-1T-0281', '02000249313', 10, 'Public Display of Affection', 'Minor', NULL, 'Recorded', '2026-10-19', '15:40:00', 'Campus Garden', 3, 2,
 'Student was observed in prolonged inappropriate public display of affection in a common area.',
 'Teacher on duty', 'Verbal warning and counseling conducted', 'Second minor offense for this student.', '2026-10-19'),

('2026-1T-0282', '02000249313', 16, 'Cheating', 'Major', 'Category A', 'Pending', '2026-11-03', '14:00:00', 'Room A-405', 3, 2,
 'Student was caught using unauthorized notes during a Computer Science midterm exam.',
 'Exam proctor and nearby students', NULL, 'Evidence collected. Investigation pending.', NULL),

('2026-1T-0283', '02000249313', 13, 'Smoking/Vaping on Campus', 'Major', 'Category A', 'Pending', '2026-11-12', '16:10:00', 'Parking Lot Area', 4, 2,
 'Student was observed vaping in the campus parking area after classes.',
 'Security personnel', NULL, 'Vape device confiscated. Awaiting disciplinary decision.', NULL);

-- 4. Sanctions for the minor cases (Verbal/Oral Warning, sanction_id = 1)
INSERT INTO case_sanctions (case_id, sanction_id, applied_date, is_completed, completion_date, notes)
VALUES
('2026-1T-0280', 1, '2026-10-05', 1, '2026-10-05', 'Verbal warning issued and documented'),
('2026-1T-0281', 1, '2026-10-19', 1, '2026-10-19', 'Verbal warning and counseling completed');

-- 5. Update offense counts
UPDATE students
SET total_offenses = (SELECT COUNT(*) FROM cases WHERE student_id = '02000249313' AND is_archived = 0),
    major_offenses = (SELECT COUNT(*) FROM cases WHERE student_id = '02000249313' AND severity = 'Major' AND is_archived = 0),
    minor_offenses = (SELECT COUNT(*) FROM cases WHERE student_id = '02000249313' AND severity = 'Minor' AND is_archived = 0),
    last_incident_date = (SELECT MAX(date_reported) FROM cases WHERE student_id = '02000249313')
WHERE student_id = '02000249313';

-- 6. Case history
INSERT INTO case_history (case_id, changed_by, action, new_value, notes, timestamp)
SELECT case_id, 2, 'Created', CONCAT('Status: ', status),
       'Case created and logged into system',
       TIMESTAMP(date_reported, COALESCE(time_reported, '08:00:00')) + INTERVAL 5 MINUTE
FROM cases
WHERE case_id IN ('2026-1T-0280', '2026-1T-0281', '2026-1T-0282', '2026-1T-0283');

-- ============================================
-- INSERT BETA STUDENT ACCOUNTS AND PROFILES
-- Login email and username: student1@sti.edu through student50@sti.edu
-- Default password for beta accounts: password
-- ============================================
UPDATE users
SET username = 'student1@sti.edu',
    full_name = 'Ariana Dela Cruz',
    contact_number = '09192345001'
WHERE email = 'student1@sti.edu';

INSERT INTO users (username, password_hash, email, full_name, role, contact_number, is_active)
WITH RECURSIVE beta_numbers AS (
    SELECT 2 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 60
)
SELECT
    CONCAT('student', n, '@sti.edu'),
    '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi',
    CONCAT('student', n, '@sti.edu'),
    CONCAT(
        ELT(n, 'Ariana', 'Beatriz', 'Caleb', 'Diana', 'Ethan', 'Faith', 'Gavin', 'Hannah', 'Ivan', 'Jasmine',
            'Kyle', 'Leah', 'Mason', 'Nadia', 'Owen', 'Priya', 'Quinn', 'Rafael', 'Samantha', 'Tristan',
            'Uma', 'Victor', 'Wendy', 'Xavier', 'Yasmin', 'Zachary', 'Amara', 'Brandon', 'Clarissa', 'Derek',
            'Elise', 'Felix', 'Grace', 'Harvey', 'Iris', 'Jonah', 'Kiara', 'Lucas', 'Maya', 'Nathan',
            'Olivia', 'Paolo', 'Regina', 'Samuel', 'Talia', 'Uriel', 'Vanessa', 'William', 'Zoe', 'Andre',
            'Bella', 'Carlos', 'Denise', 'Elijah', 'Fiona', 'Gabriel', 'Hazel', 'Isaac', 'Joy', 'Kenneth'),
        ' ',
        ELT(n, 'Dela Cruz', 'Santos', 'Reyes', 'Garcia', 'Mendoza', 'Navarro', 'Torres', 'Ramos', 'Castillo', 'Bautista',
            'Flores', 'Morales', 'Cruz', 'Villanueva', 'Gonzales', 'Aquino', 'Fernandez', 'Rivera', 'Domingo', 'Salazar',
            'Mercado', 'Pascual', 'Manalo', 'Lim', 'Tan', 'Chua', 'David', 'Hernandez', 'Lopez', 'Delos Santos',
            'Aguilar', 'Bernardo', 'Cabrera', 'Diaz', 'Espinoza', 'Fuentes', 'Gutierrez', 'Herrera', 'Ilagan', 'Jimenez',
            'King', 'Lazaro', 'Marquez', 'Natividad', 'Ocampo', 'Padilla', 'Quintana', 'Robles', 'Soriano', 'Valdez',
            'Abad', 'Briones', 'Castro', 'Dizon', 'Enriquez', 'Francisco', 'Gatchalian', 'Hizon', 'Ignacio', 'Javier')
    ),
    'student',
    CONCAT('09192345', LPAD(n, 3, '0')),
    1
FROM beta_numbers;

INSERT INTO students (student_id, user_id, first_name, last_name, middle_name, grade_year, track_course, section, student_type, status, guardian_name, guardian_contact)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 60
)
SELECT
    CONCAT('02000000', LPAD(n + 100, 3, '0')),
    u.user_id,
    ELT(n, 'Ariana', 'Beatriz', 'Caleb', 'Diana', 'Ethan', 'Faith', 'Gavin', 'Hannah', 'Ivan', 'Jasmine',
        'Kyle', 'Leah', 'Mason', 'Nadia', 'Owen', 'Priya', 'Quinn', 'Rafael', 'Samantha', 'Tristan',
        'Uma', 'Victor', 'Wendy', 'Xavier', 'Yasmin', 'Zachary', 'Amara', 'Brandon', 'Clarissa', 'Derek',
        'Elise', 'Felix', 'Grace', 'Harvey', 'Iris', 'Jonah', 'Kiara', 'Lucas', 'Maya', 'Nathan',
        'Olivia', 'Paolo', 'Regina', 'Samuel', 'Talia', 'Uriel', 'Vanessa', 'William', 'Zoe', 'Andre',
        'Bella', 'Carlos', 'Denise', 'Elijah', 'Fiona', 'Gabriel', 'Hazel', 'Isaac', 'Joy', 'Kenneth'),
    ELT(n, 'Dela Cruz', 'Santos', 'Reyes', 'Garcia', 'Mendoza', 'Navarro', 'Torres', 'Ramos', 'Castillo', 'Bautista',
        'Flores', 'Morales', 'Cruz', 'Villanueva', 'Gonzales', 'Aquino', 'Fernandez', 'Rivera', 'Domingo', 'Salazar',
        'Mercado', 'Pascual', 'Manalo', 'Lim', 'Tan', 'Chua', 'David', 'Hernandez', 'Lopez', 'Delos Santos',
        'Aguilar', 'Bernardo', 'Cabrera', 'Diaz', 'Espinoza', 'Fuentes', 'Gutierrez', 'Herrera', 'Ilagan', 'Jimenez',
        'King', 'Lazaro', 'Marquez', 'Natividad', 'Ocampo', 'Padilla', 'Quintana', 'Robles', 'Soriano', 'Valdez',
        'Abad', 'Briones', 'Castro', 'Dizon', 'Enriquez', 'Francisco', 'Gatchalian', 'Hizon', 'Ignacio', 'Javier'),
    ELT(MOD(n - 1, 10) + 1, 'Marie', 'Anne', 'Jose', 'Grace', 'Lee', 'Mae', 'Noel', 'Rose', 'Jean', 'Paul'),
    CASE WHEN n <= 25 THEN CASE WHEN MOD(n, 2) = 1 THEN '11' ELSE '12' END ELSE
        CASE 1 + MOD(n, 4) WHEN 1 THEN '1st Year' WHEN 2 THEN '2nd Year' WHEN 3 THEN '3rd Year' ELSE '4th Year' END
    END,
    CASE WHEN n <= 25 THEN ELT(MOD(n - 1, 3) + 1, 'STEM', 'ABM', 'HUMSS') ELSE ELT(MOD(n - 1, 7) + 1, 'BSIT', 'BSTM', 'BSCRIM', 'BSHM', 'BSMA', 'BMMA', 'BSCpE') END,
    CONCAT('BETA-', ELT(MOD(n - 1, 5) + 1, 'A', 'B', 'C', 'D', 'E')),
    CASE WHEN n <= 25 THEN 'SHS' ELSE 'College' END,
    CASE WHEN MOD(n, 5) = 0 THEN 'On Watch' ELSE 'Good Standing' END,
    CONCAT(ELT(MOD(n - 1, 10) + 1, 'Maria', 'Jose', 'Lourdes', 'Ramon', 'Teresa', 'Eduardo', 'Carmen', 'Felipe', 'Rosa', 'Antonio'), ' ',
           ELT(n, 'Dela Cruz', 'Santos', 'Reyes', 'Garcia', 'Mendoza', 'Navarro', 'Torres', 'Ramos', 'Castillo', 'Bautista',
               'Flores', 'Morales', 'Cruz', 'Villanueva', 'Gonzales', 'Aquino', 'Fernandez', 'Rivera', 'Domingo', 'Salazar',
               'Mercado', 'Pascual', 'Manalo', 'Lim', 'Tan', 'Chua', 'David', 'Hernandez', 'Lopez', 'Delos Santos',
               'Aguilar', 'Bernardo', 'Cabrera', 'Diaz', 'Espinoza', 'Fuentes', 'Gutierrez', 'Herrera', 'Ilagan', 'Jimenez',
               'King', 'Lazaro', 'Marquez', 'Natividad', 'Ocampo', 'Padilla', 'Quintana', 'Robles', 'Soriano', 'Valdez',
               'Abad', 'Briones', 'Castro', 'Dizon', 'Enriquez', 'Francisco', 'Gatchalian', 'Hizon', 'Ignacio', 'Javier')),
    CONCAT('09192345', LPAD(n, 3, '0'))
FROM beta_numbers
JOIN users u ON u.email = CONCAT('student', n, '@sti.edu');

-- ============================================
-- INSERT OFFENSE TYPES (Based on STI Handbook)
-- ============================================
INSERT INTO offense_types (offense_name, category, description) VALUES
('Inappropriate Campus Attire', 'Minor', 'Wearing inappropriate clothes on wash days'),
('Non-wearing of School Uniform', 'Minor', 'Not wearing uniform or improper use of ID'),
('Losing/Forgetting ID', 'Minor', 'Lost or forgot ID three times'),
('Disrespect to National Symbols', 'Minor', 'Disrespectful behavior to national symbols'),
('Improper Use of School Property', 'Minor', 'Irresponsible use of school property'),
('Gambling', 'Minor', 'Gambling within school premises'),
('Classroom Disruption', 'Minor', 'Disrupting classes or school activities'),
('Possession of Cigarettes/Vapes', 'Minor', 'Having cigarettes or vapes on person'),
('Bringing Pets', 'Minor', 'Bringing pets to school premises'),
('Public Display of Affection', 'Minor', 'Inappropriate displays of affection'),
('Repeated Minor Offenses', 'Major', 'More than three minor offenses'),
('Lending/Borrowing ID', 'Major', 'Using tampered or borrowed school ID'),
('Smoking/Vaping on Campus', 'Major', 'Smoking or vaping inside campus'),
('Intoxication', 'Major', 'Entering campus intoxicated or drinking liquor'),
('Allowing Non-STI Entry', 'Major', 'Allowing unauthorized person entry'),
('Cheating', 'Major', 'Academic dishonesty in any form'),
('Plagiarism', 'Major', 'Copying work without proper attribution'),
('Vandalism', 'Major', 'Damaging or destroying property'),
('Cyberbullying/Defamation', 'Major', 'Posting disrespectful content online'),
('Privacy Violation', 'Major', 'Recording/uploading without consent'),
('Wearing Uniform in Ill Repute Places', 'Major', 'Going to inappropriate places in uniform'),
('False Testimony', 'Major', 'Lying during official investigations'),
('Use of Profane Language', 'Major', 'Grave insult to community members'),
('Hacking', 'Major', 'Attacking computer systems'),
('Forgery', 'Major', 'Tampering records or receipts'),
('Theft', 'Major', 'Stealing school or personal property'),
('Unauthorized Material Distribution', 'Major', 'Copying/distributing school materials'),
('Embezzlement', 'Major', 'Misuse of school or organization funds'),
('Illegal Assembly', 'Major', 'Disruptive demonstrations or boycotts'),
('Immorality', 'Major', 'Acts of immoral conduct'),
('Bullying', 'Major', 'Physical, cyber, or verbal bullying'),
('Physical Assault', 'Major', 'Fighting or inflicting physical injuries'),
('Drug Use', 'Major', 'Using prohibited drugs or chemicals'),
('False Alarms', 'Major', 'False fire alarms or bomb threats'),
('Misuse of Fire Equipment', 'Major', 'Using fire equipment inappropriately'),
('Drug Possession/Sale', 'Major', 'Possessing or selling prohibited drugs'),
('Repeated Drug Use', 'Major', 'Second positive drug test after intervention'),
('Weapons Possession', 'Major', 'Carrying firearms or deadly weapons'),
('Fraternity/Sorority Membership', 'Major', 'Membership in illegal organizations'),
('Hazing', 'Major', 'Participating in hazing or initiation rites'),
('Moral Turpitude', 'Major', 'Crimes like rape, murder, homicide, etc'),
('Sexual Harassment', 'Major', 'Sexual harassment as per RA 7877'),
('Subversion/Sedition', 'Major', 'Acts of subversion, sedition, or insurgency'),
('Others', 'Minor', 'Other offenses not specifically listed');

-- ============================================
-- INSERT SANCTIONS (Based on STI Handbook)
-- ============================================
INSERT INTO sanctions (sanction_name, severity_level, description) VALUES
('Verbal/Oral Warning', 1, 'Verbal warning for first minor offense'),
('Written Apology', 1, 'Required to write apology letter'),
('Written Reprimand', 2, 'Formal written notice of violation'),
('Corrective Reinforcement (3-7 days)', 2, 'Attend classes + after-school tasks for 3 to 7 days'),
('Conference with Discipline Committee', 2, 'Meeting with parents/guardians required'),
('Suspension from Class (3-10 days)', 3, 'Cannot attend classes for 3 to 10 days'),
('Preventive Suspension', 3, 'Suspended during investigation period'),
('Non-readmission', 4, 'Denied enrollment for next term'),
('Exclusion', 5, 'Immediately removed from school'),
('Expulsion', 5, 'Disqualified from all Philippine institutions');

-- ============================================
-- INSERT BETA CASES AND SANCTIONS
-- Four cases per beta student: minor, community service, suspension, archived
-- Case IDs follow the standard format (2026-1T-XXXX), continuing after the
-- 39 regular 2026 sample cases: 2026-1T-0040 through 2026-1T-0239.
--   Student n gets: M = 4n+36, C = 4n+37, S = 4n+38, A = 4n+39
-- Beta cases are identified by student_id 02000000101-02000000150 and offense:
--   M = offense 1 (not archived), C = offense 26, S = offense 16, A = archived
-- ============================================
INSERT INTO cases (case_id, student_id, offense_id, case_type, severity, offense_category, status, date_reported, time_reported, location, reported_by, assigned_to, description, witnesses, action_taken, notes, next_hearing_date, resolved_date, is_archived, archived_at)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 60
),
beta_cases AS (
    SELECT n, 'M' AS case_kind, 0 AS k FROM beta_numbers
    UNION ALL SELECT n, 'C', 1 FROM beta_numbers
    UNION ALL SELECT n, 'S', 2 FROM beta_numbers
    UNION ALL SELECT n, 'A', 3 FROM beta_numbers
)
SELECT
    CONCAT('2026-1T-', LPAD(39 + (n - 1) * 4 + k + 1, 4, '0')),
    CONCAT('02000000', LPAD(n + 100, 3, '0')),
    CASE case_kind WHEN 'M' THEN 1 WHEN 'C' THEN 26 WHEN 'S' THEN 16 ELSE 8 END,
    CASE case_kind WHEN 'M' THEN 'Classroom Disruption' WHEN 'C' THEN 'Theft' WHEN 'S' THEN 'Cheating' ELSE 'Classroom Disruption' END,
    CASE WHEN case_kind = 'M' OR case_kind = 'A' THEN 'Minor' ELSE 'Major' END,
    CASE WHEN case_kind IN ('C', 'S') THEN 'Category A' ELSE NULL END,
    CASE case_kind WHEN 'M' THEN 'Recorded' WHEN 'C' THEN 'On Going' WHEN 'S' THEN 'On Going' ELSE 'Resolved' END,
    DATE_ADD('2026-04-01', INTERVAL (n - 1) DAY),
    '09:00:00',
    CASE case_kind WHEN 'M' THEN 'Classroom Building A' WHEN 'C' THEN 'Student Lounge' WHEN 'S' THEN 'Examination Room' ELSE 'Library' END,
    3,
    2,
    CASE case_kind
        WHEN 'M' THEN 'Student disrupted a class activity and continued after a reminder from the instructor.'
        WHEN 'C' THEN 'Student took another student''s personal property without permission and returned it after intervention.'
        WHEN 'S' THEN 'Student was found using unauthorized materials during an assessment.'
        ELSE 'Archived historical minor case retained for the student record.'
    END,
    'Class adviser and student witnesses',
    CASE case_kind WHEN 'M' THEN NULL WHEN 'C' THEN 'Restorative community service assigned' WHEN 'S' THEN 'Five-day suspension assigned' ELSE 'Case resolved and archived' END,
    CASE case_kind WHEN 'A' THEN 'Archived beta-test history record.' ELSE 'Beta testing case for discipline workflow coverage.' END,
    CASE WHEN case_kind = 'S' THEN DATE_ADD('2026-05-15', INTERVAL (n - 1) DAY) ELSE NULL END,
    CASE WHEN case_kind = 'A' THEN DATE_ADD('2026-04-05', INTERVAL (n - 1) DAY) ELSE NULL END,
    CASE WHEN case_kind = 'A' THEN 1 ELSE 0 END,
    CASE WHEN case_kind = 'A' THEN TIMESTAMP(DATE_ADD('2026-04-06', INTERVAL (n - 1) DAY), '10:00:00') ELSE NULL END
FROM beta_cases;

UPDATE users
SET manager_id = CONCAT('05000', LPAD(user_id, 6, '0'))
WHERE role = 'system_manager' AND manager_id IS NULL;

UPDATE users
SET security_id = CONCAT('04000', LPAD(user_id, 6, '0'))
WHERE role = 'security' AND security_id IS NULL;

UPDATE users
SET role_id = CASE
    WHEN role = 'teacher' THEN teacher_id
    WHEN role = 'discipline_office' THEN do_id
    WHEN role = 'student' THEN (
        SELECT student_id FROM students WHERE students.user_id = users.user_id LIMIT 1
    )
    ELSE NULL
END
WHERE role_id IS NULL AND role NOT IN ('system_manager', 'security');

INSERT INTO case_sanctions (case_id, sanction_id, applied_date, duration_days, is_completed, completion_date, notes, scheduled_date, scheduled_time, scheduled_end_time, schedule_notes)
SELECT case_id, 1, date_reported, NULL, 0, NULL, 'Minor warning recorded for beta workflow testing.', NULL, NULL, NULL, NULL
FROM cases WHERE student_id BETWEEN '02000000101' AND '02000000160' AND offense_id = 1 AND is_archived = 0
UNION ALL
SELECT case_id, 11, date_reported, 8, 0, NULL, 'Community service assignment: eight hours of supervised campus service.', DATE_ADD(date_reported, INTERVAL 3 DAY), '15:00:00', '17:00:00', 'Report to the Discipline Office service coordinator.'
FROM cases WHERE student_id BETWEEN '02000000101' AND '02000000160' AND offense_id = 26
UNION ALL
SELECT case_id, 6, date_reported, 5, 0, NULL, 'Five-day suspension pending scheduled hearing.', NULL, NULL, NULL, NULL
FROM cases WHERE student_id BETWEEN '02000000101' AND '02000000160' AND offense_id = 16
UNION ALL
SELECT case_id, 1, date_reported, NULL, 1, resolved_date, 'Historical warning completed before archival.', NULL, NULL, NULL, NULL
FROM cases WHERE student_id BETWEEN '02000000101' AND '02000000160' AND is_archived = 1;

-- ============================================
-- INSERT SAMPLE CASES (30 Total - All 2026 Cases)
-- 10 Pending, 10 On Going, 10 Resolved
-- ============================================
INSERT INTO cases (case_id, student_id, offense_id, case_type, severity, offense_category, status, date_reported, time_reported, location, reported_by, assigned_to, description, witnesses, action_taken, notes, resolved_date)
VALUES 
-- PENDING CASES (10)
('2026-1T-0001', '02000000001', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'Pending', '2026-01-15', '08:30:00', 'Building A - Room 202', 3, 2, 
 'Student arrived 20 minutes late to morning class without valid excuse.', 'Class teacher - Maria Santos', NULL, 'First offense this semester. Parent contact pending.', NULL),
('2026-1T-0002', '02000000005', 2, 'Non-wearing of School Uniform', 'Minor', NULL, 'Pending', '2026-01-18', '07:45:00', 'Main Gate Entrance', 4, 2, 
 'Student wearing improper footwear (sneakers instead of black shoes).', 'Security guard - Carlos Dela Cruz', NULL, 'Violation noted. Awaiting parent conference.', NULL),
('2026-1T-0003', '02000000010', 4, 'Losing/Forgetting ID', 'Minor', NULL, 'Pending', '2026-01-22', '07:30:00', 'Main Gate', 4, 2, 
 'Third time forgetting ID this semester. Required temporary pass to enter campus.', 'Security guard on duty', NULL, 'Pattern of negligence. Corrective action required.', NULL),
('2026-1T-0004', '02000000015', 8, 'Classroom Disruption', 'Minor', NULL, 'Pending', '2026-01-25', '10:15:00', 'Room B-203', 3, 2, 
 'Repeatedly talking during lecture despite multiple warnings from instructor.', 'Teacher and classmates (4 students)', NULL, 'Disruptive behavior affecting class learning.', NULL),
('2026-1T-0005', '02000000022', 17, 'Cheating', 'Major', 'Category A', 'Pending', '2026-02-01', '14:00:00', 'Room C-305', 3, 2, 
 'Student caught with unauthorized notes during Business Law quiz.', 'Exam proctor - Maria Santos', NULL, 'Evidence collected. Investigation pending.', NULL),
('2026-1T-0006', '02000000008', 11, 'Public Display of Affection', 'Minor', NULL, 'Pending', '2026-02-05', '12:30:00', 'Canteen Area', 3, 2, 
 'Inappropriate public display of affection observed during lunch break.', 'Teacher on duty', NULL, 'Students identified. Conference scheduled.', NULL),
('2026-1T-0007', '02000000018', 14, 'Smoking/Vaping on Campus', 'Major', 'Category A', 'Pending', '2026-02-08', '16:00:00', 'Parking Lot Area', 4, 2, 
 'Student observed vaping in campus parking area after classes.', 'Security personnel', NULL, 'Vape device confiscated. Serious violation.', NULL),
('2026-1T-0008', '02000000025', 20, 'Cyberbullying/Defamation', 'Major', 'Category B', 'Pending', '2026-02-12', '09:00:00', 'Reported Online', 3, 2, 
 'Student posted offensive remarks about classmate on social media. Screenshots provided.', 'Victim and 3 witnesses', NULL, 'Investigation ongoing. Digital evidence collected.', NULL),
('2026-1T-0009', '02000000012', 3, 'Inappropriate Campus Attire', 'Minor', NULL, 'Pending', '2026-02-14', '08:00:00', 'Main Building Lobby', 4, 2, 
 'Wearing inappropriate clothing on wash day (tank top and shorts).', 'Security guard', NULL, 'Dress code violation. First offense.', NULL),
('2026-1T-0010', '02000000020', 13, 'Lending/Borrowing ID', 'Major', 'Category A', 'Pending', '2026-02-18', '07:50:00', 'Main Gate', 4, 2, 
 'Student caught using another student''s ID to enter campus.', 'Security team', NULL, 'Serious policy violation. Both students identified.', NULL),

-- ON GOING CASES (10)
('2026-1T-0011', '02000000003', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'On Going', '2026-01-10', '08:45:00', 'Building C - Room 301', 3, 2, 
 'Multiple tardiness incidents. Fourth occurrence this month.', 'Subject teacher', 'Parent conference scheduled for next week', 'Pattern of behavior noted. Monitoring progress.', NULL),
('2026-1T-0012', '02000000007', 8, 'Classroom Disruption', 'Minor', NULL, 'On Going', '2026-01-14', '13:30:00', 'Computer Lab 2', 3, 2, 
 'Playing games during computer class instead of following lesson.', 'Lab instructor + student witnesses', 'Written warning issued. Counseling in progress', 'Second offense. Behavioral intervention ongoing.', NULL),
('2026-1T-0013', '02000000016', 17, 'Cheating', 'Major', 'Category A', 'On Going', '2026-01-20', '15:00:00', 'Room A-405', 3, 2, 
 'Copying answers from classmate during Programming exam.', 'Exam proctor and nearby students', 'Exam paper confiscated. Case under review', 'Investigating full extent of academic dishonesty.', NULL),
('2026-1T-0014', '02000000021', 19, 'Vandalism', 'Major', 'Category B', 'On Going', '2026-01-28', '17:00:00', 'Boys Restroom - 2nd Floor', 4, 2, 
 'Graffiti found on restroom walls. Security footage identified student.', 'Janitor and security personnel', 'Student admitted offense. Restitution plan being prepared', 'To pay for cleaning and perform community service.', NULL),
('2026-1T-0015', '02000000013', 2, 'Non-wearing of School Uniform', 'Minor', NULL, 'On Going', '2026-02-02', '07:40:00', 'Main Entrance', 4, 2, 
 'Repeated uniform violations - wearing casual jacket over uniform.', 'Security guard', 'Student counseled. Monitoring compliance', 'Third violation. Escalation to parents needed.', NULL),
('2026-1T-0016', '02000000026', 24, 'Use of Profane Language', 'Major', 'Category B', 'On Going', '2026-02-06', '11:30:00', 'Hallway - Building B', 3, 2, 
 'Student used profane and insulting language towards another student during argument.', 'Multiple students (5 witnesses)', 'Both parties interviewed. Mediation scheduled', 'Requires conflict resolution intervention.', NULL),
('2026-1T-0017', '02000000009', 10, 'Bringing Pets', 'Minor', NULL, 'On Going', '2026-02-10', '08:15:00', 'Student Parking', 4, 2, 
 'Student brought pet cat to campus. Found in student locker area.', 'Security and students', 'Pet removed. Parent contacted to retrieve animal', 'Student claims forgot pet was in bag.', NULL),
('2026-1T-0018', '02000000023', 18, 'Plagiarism', 'Major', 'Category A', 'On Going', '2026-02-15', '10:00:00', 'Library - Research Area', 3, 2, 
 'Major project submitted with plagiarized content. Similarity check confirmed.', 'Subject teacher', 'Student being interviewed. Sources being verified', 'Academic integrity violation under investigation.', NULL),
('2026-1T-0019', '02000000011', 6, 'Improper Use of School Property', 'Minor', NULL, 'On Going', '2026-02-17', '14:30:00', 'Gym Equipment Room', 3, 2, 
 'Using gym equipment without authorization and leaving equipment damaged.', 'PE teacher', 'Student to repair/replace damaged equipment', 'Assessing extent of damage and responsibility.', NULL),
('2026-1T-0020', '02000000027', 16, 'Allowing Non-STI Entry', 'Major', 'Category A', 'On Going', '2026-02-20', '12:00:00', 'Campus Gate B', 4, 2, 
 'Student allowed unauthorized person to enter campus using student ID.', 'Security personnel', 'Investigation ongoing. Reviewing security footage', 'Security breach. Determining appropriate sanction.', NULL),

-- RESOLVED CASES (10)
('2026-1T-0021', '02000000002', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'Resolved', '2026-01-08', '08:20:00', 'Room A-101', 3, 2, 
 'Student late to first period class.', 'Class teacher', 'Verbal warning issued', 'Student apologized. No repeat incidents.', '2026-01-08'),
('2026-1T-0022', '02000000006', 2, 'Non-wearing of School Uniform', 'Minor', NULL, 'Resolved', '2026-01-12', '07:50:00', 'Main Gate', 4, 2, 
 'Missing school ID lanyard. Wearing ID in pocket instead.', 'Security guard', 'Written reprimand. Student complied immediately', 'Issue resolved. Student purchased new lanyard.', '2026-01-12'),
('2026-1T-0023', '02000000014', 8, 'Classroom Disruption', 'Minor', NULL, 'Resolved', '2026-01-16', '11:00:00', 'Room B-205', 3, 2, 
 'Using mobile phone during class time.', 'Subject teacher', 'Phone confiscated and returned after class', 'Student acknowledged violation. Committed to improvement.', '2026-01-16'),
('2026-1T-0024', '02000000019', 11, 'Public Display of Affection', 'Minor', NULL, 'Resolved', '2026-01-24', '15:30:00', 'Campus Garden', 3, 2, 
 'Holding hands and hugging in public areas beyond appropriate behavior.', 'Teacher on duty', 'Counseling session conducted with both students', 'Students understood policies. No further incidents.', '2026-01-25'),
('2026-1T-0025', '02000000004', 5, 'Disrespect to National Symbols', 'Minor', NULL, 'Resolved', '2026-01-30', '07:00:00', 'Flag Ceremony Area', 3, 2, 
 'Not standing properly during flag ceremony. Talking during national anthem.', 'Multiple teachers', 'Student counseled on civic responsibility', 'Student apologized. Attended values education session.', '2026-01-30'),
('2026-1T-0026', '02000000017', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'Resolved', '2026-02-03', '09:00:00', 'Corridor Building A', 3, 2, 
 'Running in hallways during class hours.', 'Teacher on duty', 'Verbal warning given', 'Student complied. Safety rules explained.', '2026-02-03'),
('2026-1T-0027', '02000000024', 8, 'Classroom Disruption', 'Minor', NULL, 'Resolved', '2026-02-07', '10:45:00', 'Science Laboratory', 3, 2, 
 'Horseplay during lab experiment causing minor disturbance.', 'Lab teacher and classmates', 'Student reprimanded. Safety protocols reviewed', 'No damage occurred. Behavior corrected.', '2026-02-07'),
('2026-1T-0028', '02000000028', 2, 'Non-wearing of School Uniform', 'Minor', NULL, 'Resolved', '2026-02-11', '07:55:00', 'Campus Entrance', 4, 2, 
 'Wearing colored socks instead of regulation white socks.', 'Security guard', 'Student borrowed proper socks from office', 'Minor violation. Corrected immediately.', '2026-02-11'),
('2026-1T-0029', '02000000029', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'Resolved', '2026-02-16', '08:10:00', 'Room C-202', 3, 2, 
 'Sleeping during class session.', 'Subject teacher', 'Student woken and counseled', 'Medical issue ruled out. Student committed to stay alert.', '2026-02-16'),
('2026-1T-0030', '02000000030', 6, 'Improper Use of School Property', 'Minor', NULL, 'Resolved', '2026-02-19', '13:00:00', 'Library', 3, 2, 
 'Left library books on table instead of returning to proper shelf.', 'Librarian', 'Student reminded of library rules', 'Student apologized and returned books properly.', '2026-02-19'),

-- MISSING COURSE COVERAGE CASES (9 total - one for each previously unrepresented course)
('2026-1T-0031', '02000000031', 8, 'Classroom Disruption', 'Minor', NULL, 'Pending', '2026-03-03', '09:15:00', 'BSA Seminar Room', 3, 2,
 'Student was repeatedly using a phone during a guest lecture and ignored the instructor''s reminders.', 'Faculty coordinator and classmates', NULL, 'Issue documented for first semester monitoring.', NULL),
('2026-1T-0032', '02000000032', 17, 'Cheating', 'Major', 'Category A', 'On Going', '2026-03-05', '13:45:00', 'Room BSMA-212', 3, 2,
 'Student was seen copying answers from a classmate during a management case analysis quiz.', 'Quiz proctor and witness student', 'Answer sheet confiscated and investigation ongoing', 'Academic integrity violation under review.', NULL),
('2026-1T-0033', '02000000033', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'Recorded', '2026-03-08', '08:10:00', 'Hospitality Lab', 3, 2,
 'Student arrived late without valid excuse during practical kitchen orientation.', 'Supervisor and classmates', 'Verbal warning issued', 'Student has been reminded to comply with punctuality rules.', '2026-03-08'),
('2026-1T-0034', '02000000034', 11, 'Public Display of Affection', 'Minor', NULL, 'Pending', '2026-03-10', '12:40:00', 'Student Lounge', 3, 2,
 'Students were observed engaging in inappropriate affectionate behavior in a common area.', 'Teacher on duty', NULL, 'Counseling is pending parent notification.', NULL),
('2026-1T-0035', '02000000035', 14, 'Smoking/Vaping on Campus', 'Major', 'Category A', 'On Going', '2026-03-12', '16:20:00', 'Engineering Building Gate', 4, 2,
 'Student was observed vaping near the engineering building after class hours.', 'Security guard on posted duty', 'Confiscated item and student was brought to DO office', 'The case is still under administrative review.', NULL),
('2026-1T-0036', '02000000036', 10, 'Bringing Pets', 'Minor', NULL, 'Unrecorded', '2026-03-14', '08:45:00', 'Communication Arts Lobby', 4, 2,
 'Student brought a small dog to campus in a carrier, causing concern among campus staff.', 'Security guard', 'Pet was removed and parent was contacted', 'Student was advised on policy compliance.', '2026-03-14'),
('2026-1T-0037', '02000000037', 20, 'Cyberbullying/Defamation', 'Major', 'Category B', 'Pending', '2026-03-15', '09:55:00', 'Reported Online', 3, 2,
 'Student posted insulting comments about a classmate in a social media group chat.', 'Victim and peer witnesses', NULL, 'Digital evidence is under documentation and review.', NULL),
('2026-1T-0038', '02000000038', 5, 'Disrespect to National Symbols', 'Minor', NULL, 'Recorded', '2026-03-17', '07:20:00', 'Flag Ceremony Area', 3, 2,
 'Student was inattentive and talking during the flag ceremony while the anthem was playing.', 'Program adviser', 'Student was reminded of civic values', 'Case closed after a brief remediation session.', '2026-03-17'),
('2026-1T-0039', '02000000039', 16, 'Allowing Non-STI Entry', 'Major', 'Category A', 'Pending', '2026-03-19', '18:05:00', 'Campus Gate B', 4, 2,
 'Student allowed an unregistered visitor to pass through the gate using the student''s credentials.', 'Security team', NULL, 'Investigation continues with CCTV review.', NULL),

-- 2025 CASES (10 - Previous Year Cases)
('2025-1T-0001', '02000000001', 1, 'Non-adherence to Student Decorum', 'Minor', NULL, 'Resolved', '2025-03-15', '08:15:00', 'Building A - Room 201', 3, 2, 
 'Student arrived 15 minutes late to first period class without valid excuse.', 'Class teacher - Maria Santos', 'Verbal warning issued', 'First offense for this semester. Student apologized and committed to punctuality.', '2025-03-15'),
('2025-1T-0002', '02000000005', 2, 'Non-wearing of School Uniform', 'Minor', NULL, 'Resolved', '2025-04-20', '07:45:00', 'Main Gate Entrance', 4, 2, 
 'Student entered campus wearing casual clothes (jeans and t-shirt) instead of proper uniform.', 'Security guard - Carlos Dela Cruz', 'Written reprimand issued, student changed to proper uniform', 'Student claimed uniform was being washed. Parent notified.', '2025-04-20'),
('2025-1T-0003', '02000000016', 8, 'Classroom Disruption', 'Minor', NULL, 'Resolved', '2025-05-10', '10:30:00', 'Computer Laboratory 3', 3, 2, 
 'Student was repeatedly talking and laughing loudly during programming class, disturbing other students.', 'Teacher: Maria Santos; Classmates: 3 students', 'Student conference held. Written warning issued', 'Multiple warnings given during class. Behavior improved after conference.', '2025-05-12'),
('2025-1T-0004', '02000000022', 17, 'Cheating', 'Major', 'Category A', 'Resolved', '2025-06-14', '14:00:00', 'Room B-305', 3, 2, 
 'Student caught with written notes hidden in calculator case during Business Mathematics midterm exam.', 'Proctor: Maria Santos; Student seated nearby: 2 witnesses', 'Exam grade forfeited. 3-day corrective reinforcement applied', 'Major offense documented. Parent conference held. Student completed sanction.', '2025-06-20'),
('2025-1T-0005', '02000000009', 4, 'Losing/Forgetting ID', 'Minor', NULL, 'Resolved', '2025-07-01', '07:30:00', 'Main Gate', 4, 2, 
 'Student forgot ID for the third time this semester. Unable to enter campus without temporary pass.', 'Security guard on duty', 'Written warning issued. Temporary ID provided', 'Third occurrence. Student advised on responsibility. No further incidents.', '2025-07-01'),
('2025-1T-0006', '02000000008', 14, 'Smoking/Vaping on Campus', 'Major', 'Category A', 'Resolved', '2025-08-10', '12:15:00', 'Behind Gymnasium', 4, 2, 
 'Student caught smoking cigarettes in restricted area behind the gymnasium during lunch break.', 'Security guard + 1 janitor', 'Student brought to DO office, cigarettes confiscated. 7-day suspension applied', 'Student admitted to offense. Parent contacted immediately. Suspension completed. Under watch.', '2025-08-20'),
('2025-1T-0007', '02000000017', 11, 'Public Display of Affection', 'Minor', NULL, 'Resolved', '2025-09-20', '16:45:00', 'Student Lounge', 3, 2, 
 'Students engaged in inappropriate public display of affection (prolonged embrace and kissing) in student common area.', 'Teacher on duty + 5 students present', 'Verbal warning, counseling session conducted', 'Both students counseled on appropriate campus behavior. First offense.', '2025-09-20'),
('2025-1T-0008', '02000000003', 19, 'Vandalism', 'Major', 'Category B', 'Resolved', '2025-10-02', '17:30:00', 'Restroom - 3rd Floor Building C', 4, 2, 
 'Student caught spray painting graffiti on restroom walls. Security footage confirmed identity.', 'Security personnel, janitor who discovered vandalism', 'Student questioned, admitted to offense. Community service completed', 'Student paid for repainting costs and performed 20 hours community service. Parent meeting held.', '2025-10-15'),
('2025-1T-0009', '02000000024', 10, 'Bringing Pets', 'Minor', NULL, 'Resolved', '2025-11-15', '08:00:00', 'Parking Area', 4, 2, 
 'Student brought a small dog to campus in backpack. Animal was discovered during routine inspection.', 'Security guard at entrance', 'Pet removed from campus, parent called to pick up animal', 'Student unaware of policy. Educational discussion conducted. No malicious intent.', '2025-11-15'),
('2025-1T-0010', '02000000021', 20, 'Cyberbullying/Defamation', 'Major', 'Category B', 'Resolved', '2025-12-01', '09:00:00', 'Reported online, investigated in DO Office', 3, 2, 
 'Student posted derogatory and insulting comments about a classmate on social media group. Screenshots provided as evidence.', 'Victim student + 3 classmates who witnessed posts', 'Investigation completed. Mediation held. 5-day suspension applied', 'Serious case. Both students and parents called for mediation. Student completed suspension and apologized.', '2025-12-10');

-- Minor cases use recording status instead of the major-case workflow statuses.
UPDATE cases
SET status = CASE WHEN status = 'Pending' THEN 'Unrecorded' ELSE 'Recorded' END
WHERE severity = 'Minor';
-- ============================================
-- UPDATE STUDENT OFFENSE COUNTS
-- ============================================
UPDATE students 
SET 
    total_offenses = (SELECT COUNT(*) FROM cases WHERE student_id = students.student_id AND is_archived = 0),
    major_offenses = (SELECT COUNT(*) FROM cases WHERE student_id = students.student_id AND severity = 'Major' AND is_archived = 0),
    minor_offenses = (SELECT COUNT(*) FROM cases WHERE student_id = students.student_id AND severity = 'Minor' AND is_archived = 0),
    last_incident_date = (SELECT MAX(date_reported) FROM cases WHERE student_id = students.student_id)
WHERE student_id IN (
    SELECT student_id
    FROM (SELECT DISTINCT student_id FROM cases) AS temp
);

-- ============================================
-- INSERT CASE HISTORY FOR ALL CASES
-- ============================================
INSERT INTO case_history (case_id, changed_by, action, new_value, notes, timestamp)
SELECT 
    case_id,
    2,
    'Created',
    CONCAT('Status: ', status),
    'Case created and logged into system',
    TIMESTAMP(date_reported, COALESCE(time_reported, '08:00:00')) + INTERVAL 5 MINUTE
FROM cases;

-- ============================================
-- INSERT SAMPLE LOST & FOUND ITEMS
-- ============================================
INSERT INTO lost_found_items (item_id, item_name, category, found_location, date_found, status, description)
VALUES 
('LF-2023-1T-0001', 'Backpack', 'Bags', 'Cafeteria', '2023-10-14', 'Unclaimed', 'Blue JanSport backpack with laptop'),
('LF-2023-1T-0002', 'Water Bottle', 'Accessories', 'Gym', '2023-10-13', 'Unclaimed', 'Stainless steel water bottle 500ml'),
('LF-2023-1T-0003', 'Textbook', 'Books', 'Library', '2023-10-12', 'Claimed', 'Grade 11 Math textbook'),
('LF-2023-1T-0004', 'Calculator', 'Electronics', 'Room C401', '2023-10-08', 'Claimed', 'Scientific calculator Casio fx-991'),
('LF-2026-1T-0001', 'Mobile Phone', 'Electronics', 'Canteen', '2026-02-18', 'Unclaimed', 'iPhone 12 with black case'),
('LF-2026-1T-0002', 'Wallet', 'Personal Items', 'Boys Restroom', '2026-02-17', 'Claimed', 'Brown leather wallet with ID card inside'),
('LF-2026-1T-0003', 'Jacket', 'Clothing', 'Gym', '2026-02-16', 'Unclaimed', 'Black and red Nike windbreaker size M'),
('LF-2026-1T-0004', 'Headphones', 'Electronics', 'Audio Lab', '2026-02-15', 'Unclaimed', 'Sony WH-CH720N wireless headphones, black'),
('LF-2026-1T-0005', 'Keys', 'Personal Items', 'Parking Lot', '2026-02-14', 'Unclaimed', 'Set of 3 keys with blue keychain'),
('LF-2026-1T-0006', 'Pen Drive', 'Electronics', 'Computer Lab 2', '2026-02-13', 'Unclaimed', '64GB Kingston DataTraveler pen drive'),
('LF-2026-1T-0007', 'Scarf', 'Clothing', 'Building A Hallway', '2026-02-12', 'Claimed', 'Maroon wool scarf with STI logo'),
('LF-2026-1T-0008', 'Notebook', 'Books', 'Student Lounge', '2026-02-11', 'Unclaimed', 'Spiral-bound notebook with name "Maria" written inside'),
('LF-2026-1T-0009', 'Watch', 'Accessories', 'Cafeteria', '2026-02-10', 'Claimed', 'Casio digital watch with blue band'),
('LF-2026-1T-0010', 'School ID', 'Personal Items', 'Main Gate', '2026-02-09', 'Unclaimed', 'STI School ID - Student ID: 02000000015'),
('LF-2026-1T-0011', 'Hand Sanitizer', 'Accessories', 'Classroom Building B', '2026-02-08', 'Unclaimed', 'Pump bottle 250ml, lavender scent'),
('LF-2026-1T-0012', 'USB Cable', 'Electronics', 'Library - Research Area', '2026-02-07', 'Unclaimed', 'Type-C charging cable 2 meters'),
('LF-2026-1T-0013', 'Lunch Box', 'Bags', 'Cafeteria', '2026-02-06', 'Claimed', 'Stainless steel lunch container with handle'),
('LF-2026-1T-0014', 'Baseball Cap', 'Clothing', 'Sports Complex', '2026-02-05', 'Unclaimed', 'Red and white STI Esports tournament cap'),
('LF-2026-1T-0015', 'Earbuds', 'Electronics', 'Classroom C-305', '2026-02-04', 'Unclaimed', 'Apple AirPods with charging case'),
('LF-2026-1T-0016', 'Sports Medal', 'Personal Items', 'Gym', '2026-02-03', 'Unclaimed', 'Gold medal from 2026 Sports Festival');

-- ============================================
-- INSERT BETA LOST & FOUND ITEMS
-- ============================================
INSERT INTO lost_found_items (item_id, item_name, category, found_location, date_found, status, description, finder_name, finder_student_id)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 60
)
SELECT
    CONCAT('BETA-LF-', LPAD(n, 3, '0')),
    ELT(MOD(n - 1, 10) + 1, 'Wireless Mouse', 'Umbrella', 'Notebook', 'Backpack', 'School ID', 'Water Bottle', 'USB Drive', 'Jacket', 'Calculator', 'Keychain'),
    ELT(MOD(n - 1, 10) + 1, 'Electronics', 'Accessories', 'Books', 'Bags', 'ID/Documents', 'Accessories', 'Electronics', 'Clothing', 'Electronics', 'Keys'),
    ELT(MOD(n - 1, 10) + 1, 'Computer Lab 1', 'Main Gate', 'Library', 'Cafeteria', 'Building A Lobby', 'Gym', 'Computer Lab 2', 'Student Lounge', 'Room C-401', 'Parking Lot'),
    DATE_ADD('2026-05-01', INTERVAL (n - 1) DAY),
    CASE WHEN MOD(n, 4) = 0 THEN 'Claimed' ELSE 'Unclaimed' END,
    CONCAT('Beta testing lost-and-found item ', n, '; description and claim workflow record.'),
    CONCAT('Beta Finder ', n),
    CONCAT('02000000', LPAD(MOD(n - 1, 60) + 101, 3, '0'))
FROM beta_numbers;

-- ============================================
-- INSERT BETA NOTIFICATIONS
-- One "reported" notification per active beta case (minor, community service, suspension).
-- The archived case gets no notification.
-- Lost-and-found notifications are intentionally NOT created for beta students.
-- Case IDs: M = 4n+36, C = 4n+37, S = 4n+38
-- ============================================
INSERT INTO notifications (user_id, title, message, type, related_id, is_read)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 60
),
beta_notifications AS (
    SELECT n, 1 AS notification_kind FROM beta_numbers
    UNION ALL SELECT n, 2 FROM beta_numbers
    UNION ALL SELECT n, 3 FROM beta_numbers
)
SELECT
    u.user_id,
    'Case Reported',
    CONCAT('You have been reported for ', c.case_type, ' (Case ', c.case_id, ').'),
    'case_update',
    c.case_id,
    0
FROM beta_notifications bn
JOIN users u ON u.email = CONCAT('student', bn.n, '@sti.edu')
JOIN cases c ON c.case_id = CONCAT('2026-1T-', LPAD(4 * bn.n + 35 + bn.notification_kind, 4, '0'));

-- ============================================
-- INSERT BETA SCHEDULED HEARINGS
-- One hearing event per beta student (linked to the suspension case 2026-1T-(4n+38))
-- ============================================
INSERT INTO calendar_events (event_name, event_date, event_time, event_end_time, category, description, location, created_by, target_user_id)
WITH RECURSIVE beta_numbers AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM beta_numbers WHERE n < 60
)
SELECT
    CONCAT('Scheduled Hearing - Case 2026-1T-', LPAD(4 * n + 38, 4, '0')),
    DATE_ADD('2026-05-15', INTERVAL (n - 1) DAY),
    '10:00:00',
    '11:00:00',
    'Hearing',
    CONCAT('Beta testing scheduled hearing for suspension case 2026-1T-', LPAD(4 * n + 38, 4, '0'), '.'),
    'Discipline Office Hearing Room',
    2,
    u.user_id
FROM beta_numbers
JOIN users u ON u.email = CONCAT('student', n, '@sti.edu');

-- ============================================
-- INSERT BETA STAFF HEARINGS AND NOTIFICATIONS
-- Hearing notifications redirect to the calendar.
-- Password-reset notifications redirect to user management.
-- ============================================
INSERT INTO calendar_events
    (event_name, event_date, event_time, event_end_time, category, description, location, created_by, target_user_id)
VALUES
('Beta Hearing - Case 2026-1T-0254', '2026-11-10', '09:00:00', '10:00:00', 'Hearing', 'Beta testing hearing for Business & Management.', 'Room Beta 1', 2, (SELECT user_id FROM users WHERE username = 'business.head@sti.edu')),
('Beta Hearing - Case 2026-1T-0266', '2026-11-11', '10:00:00', '11:00:00', 'Hearing', 'Beta testing hearing for Information Technology.', 'Room Beta 2', 2, (SELECT user_id FROM users WHERE username = 'it.head@sti.edu')),
('Beta Hearing - Case 2026-1T-0278', '2026-11-12', '13:00:00', '14:00:00', 'Hearing', 'Beta testing hearing for Hospitality Management.', 'Room Beta 3', 2, (SELECT user_id FROM users WHERE username = 'hospitality.head@sti.edu'));

INSERT INTO notifications (user_id, title, message, type, related_id, is_read)
SELECT
    u.user_id,
    'Hearing Invitation',
    CONCAT('Beta testing hearing for ', SUBSTRING_INDEX(SUBSTRING_INDEX(e.event_name, 'Case ', -1), ' ', 1),
           ' is scheduled on ', e.event_date, ' at ', TIME_FORMAT(e.event_time, '%l:%i %p'),
           '. Location: ', e.location, '.'),
    'hearing_invitation',
    CONCAT('hearing:', SUBSTRING_INDEX(SUBSTRING_INDEX(e.event_name, 'Case ', -1), ' ', 1), ':', e.event_id, ':', e.event_date, ':',
           e.event_time, ':', e.event_end_time),
    0
FROM calendar_events e
JOIN users u ON u.user_id = e.target_user_id
WHERE e.event_name LIKE 'Beta Hearing - Case %';

INSERT INTO notifications (user_id, title, message, type, related_id, is_read)
SELECT
    admin.user_id,
    'Password Reset Request',
    CONCAT('Beta testing password reset request for ', teacher.email, '.'),
    'password_reset_request',
    CONCAT('password_reset:', teacher.user_id),
    0
FROM users admin
CROSS JOIN users teacher
WHERE admin.username LIKE 'admin__@sti.edu'
  AND teacher.username LIKE 'teacher__@sti.edu';

-- ============================================
-- INSERT WATCH LIST ENTRIES
-- ============================================
INSERT INTO watch_list (student_id, reason, added_by, added_date, notes)
VALUES 
('02000000022', 'Multiple major offenses: Cheating and other violations. Requires close monitoring.', 2, '2026-02-01', 
 'Student requires close monitoring. Consider probation if another offense occurs.'),
('02000000008', 'Major offense: Smoking on campus. Multiple previous violations. On watch list.', 2, '2026-02-05', 
 'Requires behavioral intervention. Parent involvement necessary.');

-- ============================================
-- INSERT SAMPLE SANCTIONS APPLIED
-- ============================================
INSERT INTO case_sanctions (case_id, sanction_id, applied_date, is_completed, completion_date, notes)
VALUES
-- 2026 ON GOING CASES (Incomplete sanctions)
('2026-1T-0011', 1, '2026-01-10', 0, NULL, 'Written warning issued. Counseling in progress'),
('2026-1T-0012', 1, '2026-01-14', 0, NULL, 'Written warning issued. Behavioral intervention ongoing'),
('2026-1T-0013', 4, '2026-01-20', 0, NULL, 'Corrective reinforcement pending. Academic dishonesty review ongoing'),
('2026-1T-0014', 2, '2026-01-28', 0, NULL, 'Community service and restitution plan being prepared'),
('2026-1T-0015', 1, '2026-02-02', 0, NULL, 'Written warning issued. Monitoring compliance'),
('2026-1T-0016', 1, '2026-02-06', 0, NULL, 'Counseling and mediation being scheduled'),
('2026-1T-0017', 1, '2026-02-10', 0, NULL, 'Written warning issued. Educational discussion pending'),
('2026-1T-0018', 4, '2026-02-15', 0, NULL, 'Academic integrity investigation ongoing. Sanction pending'),
('2026-1T-0019', 3, '2026-02-17', 0, NULL, 'Restitution for equipment damage pending'),
('2026-1T-0020', 6, '2026-02-20', 0, NULL, 'Investigation ongoing. Suspension decision pending'),
-- 2026 RESOLVED CASES (Completed sanctions)
('2026-1T-0021', 1, '2026-01-08', 1, '2026-01-08', 'Student acknowledged warning and committed to improvement'),
('2026-1T-0022', 3, '2026-01-12', 1, '2026-01-12', 'Written reprimand issued and filed'),
('2026-1T-0023', 1, '2026-01-16', 1, '2026-01-16', 'Verbal warning issued and documented'),
('2026-1T-0024', 1, '2026-01-24', 1, '2026-01-25', 'Counseling completed with both students'),
('2026-1T-0025', 2, '2026-01-30', 1, '2026-01-30', 'Values education session completed'),
('2026-1T-0026', 1, '2026-02-03', 1, '2026-02-03', 'Safety rules explained and acknowledged'),
('2026-1T-0027', 3, '2026-02-07', 1, '2026-02-07', 'Lab safety protocols reviewed'),
('2026-1T-0028', 1, '2026-02-11', 1, '2026-02-11', 'Verbal warning issued. Minor violation corrected'),
('2026-1T-0029', 1, '2026-02-16', 1, '2026-02-16', 'Student counseled. Committed to classroom attentiveness'),
('2026-1T-0030', 1, '2026-02-19', 1, '2026-02-19', 'Library rules reviewed with student'),
-- 2025 Case Sanctions (All Resolved)
('2025-1T-0001', 1, '2025-03-15', 1, '2025-03-15', 'Verbal warning issued. Student committed to punctuality'),
('2025-1T-0002', 3, '2025-04-20', 1, '2025-04-20', 'Written reprimand issued and filed'),
('2025-1T-0003', 3, '2025-05-10', 1, '2025-05-12', 'Written warning issued after conference'),
('2025-1T-0004', 4, '2025-06-14', 1, '2025-06-20', '3-day corrective reinforcement completed'),
('2025-1T-0005', 3, '2025-07-01', 1, '2025-07-01', 'Written warning issued for third ID violation'),
('2025-1T-0006', 6, '2025-08-10', 1, '2025-08-17', '7-day suspension completed. Major offense documented'),
('2025-1T-0007', 1, '2025-09-20', 1, '2025-09-20', 'Counseling session completed with both students'),
('2025-1T-0008', 2, '2025-10-02', 1, '2025-10-15', 'Community service and restitution completed'),
('2025-1T-0009', 1, '2025-11-15', 1, '2025-11-15', 'Educational discussion conducted about campus policies'),
('2025-1T-0010', 6, '2025-12-01', 1, '2025-12-10', '5-day suspension completed. Mediation successful');

-- ============================================
-- INSERT SAMPLE NOTIFICATIONS
-- ============================================
INSERT INTO notifications (user_id, title, message, type, related_id, is_read)
VALUES
(2, 'New Case Reported', 'New cyberbullying case 2026-1T-0008 requires immediate attention', 'case_update', '2026-1T-0008', 0),
(2, 'Major Violation', 'Case 2026-1T-0007 (Vaping on Campus) requires decision on sanctions', 'case_update', '2026-1T-0007', 0),
(2, 'Active Investigation', 'Case 2026-1T-0005 (Cheating) is currently under investigation', 'case_update', '2026-1T-0005', 1),
(2, 'Pending Action', 'Case 2026-1T-0010 (ID Violation) awaits disciplinary action', 'case_update', '2026-1T-0010', 0);

-- ============================================
-- FINAL VERIFICATION & SUMMARY
-- ============================================

SELECT 
    'Total Students' AS metric, 
    COUNT(*) AS count 
FROM students
UNION ALL
SELECT 
    'SHS Students', 
    COUNT(*) 
FROM students 
WHERE student_type = 'SHS'
UNION ALL
SELECT 
    'College Students', 
    COUNT(*) 
FROM students 
WHERE student_type = 'College'
UNION ALL
SELECT 
    'Total Cases', 
    COUNT(*) 
FROM cases
UNION ALL
SELECT 
    'Active Cases', 
    COUNT(*) 
FROM cases 
WHERE is_archived = 0
UNION ALL
SELECT 
    '2026 Cases', 
    COUNT(*) 
FROM cases 
WHERE case_id LIKE '2026-1T-%'
UNION ALL
SELECT 
    '2025 Cases', 
    COUNT(*) 
FROM cases 
WHERE case_id LIKE '2025-1T-%'
UNION ALL
SELECT 
    'Offense Types', 
    COUNT(*) 
FROM offense_types
UNION ALL
SELECT 
    'Sanctions', 
    COUNT(*) 
FROM sanctions
UNION ALL
SELECT 
    'Users', 
    COUNT(*) 
FROM users
UNION ALL
SELECT 
    'Lost & Found Items', 
    COUNT(*) 
FROM lost_found_items
UNION ALL
SELECT 
    'Watch List Entries', 
    COUNT(*) 
FROM watch_list;
SELECT
    'Beta Students',
    COUNT(*)
FROM users
WHERE email REGEXP '^student([1-9]|[1-4][0-9]|50)@sti[.]edu$';
SELECT
    'Beta Cases',
    COUNT(*)
FROM cases
WHERE student_id BETWEEN '02000000101' AND '02000000150';
SELECT
    'Beta Archived Cases',
    COUNT(*)
FROM cases
WHERE student_id BETWEEN '02000000101' AND '02000000150' AND is_archived = 1;
SELECT
    'Beta Notifications',
    COUNT(*)
FROM notifications n
JOIN users u ON u.user_id = n.user_id
WHERE u.email REGEXP '^student([1-9]|[1-4][0-9]|50)@sti[.]edu$';
SELECT
    'Beta Scheduled Hearings',
    COUNT(*)
FROM calendar_events
WHERE description LIKE 'Beta testing scheduled hearing%';
SELECT 
    track_course AS 'Track/Course',
    student_type AS 'Type',
    COUNT(*) AS 'Count'
FROM students
GROUP BY track_course, student_type
ORDER BY student_type, COUNT(*) DESC;
SELECT 
    case_id AS 'Case ID',
    student_id AS 'Student ID',
    case_type AS 'Offense Type',
    severity AS 'Severity',
    status AS 'Status',
    date_reported AS 'Date'
FROM cases
ORDER BY date_reported DESC;
SELECT 
    case_id AS 'Case ID',
    student_id AS 'Student ID',
    case_type AS 'Offense Type',
    severity AS 'Severity',
    status AS 'Status',
    date_reported AS 'Date'
FROM cases
WHERE case_id LIKE '2026-1T-%'
ORDER BY date_reported;
SELECT 
    case_id AS 'Case ID',
    student_id AS 'Student ID',
    case_type AS 'Offense Type',
    severity AS 'Severity',
    status AS 'Status',
    date_reported AS 'Date'
FROM cases
WHERE case_id LIKE '2025-1T-%'
ORDER BY date_reported;
SELECT 
    s.student_id AS 'Student ID',
    CONCAT(s.first_name, ' ', s.last_name) AS 'Student Name',
    s.track_course AS 'Track/Course',
    s.total_offenses AS 'Total',
    s.major_offenses AS 'Major',
    s.minor_offenses AS 'Minor',
    s.status AS 'Status'
FROM students s
WHERE s.total_offenses > 0
ORDER BY s.total_offenses DESC, s.major_offenses DESC;

SET FOREIGN_KEY_CHECKS = 1;