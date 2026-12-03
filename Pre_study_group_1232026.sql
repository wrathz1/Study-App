/*
Chihean Jones 
Start date: 10/20/2026 
End date: 05/??/2027 
Goal: Create a database for the study app needed to run for the study needed for 
CPSC 354-355.
Needed: 
 --> Create a hashing for user passwords (for security)
 --> Be capable of storing and pushing user data 
 --> Allow the data to be modified/manipulated. 
 
 Starting out:
 -- take in a login from a user
 ----> should be able to take any password at first 
 
Figure out how to connect this code to an app. 

Citations

Author: Geekforgeeks (no name listed) 
Title: JWT Authentication With Refresh Tokens
Retrieved on 11/2/2026 from https://www.geeksforgeeks.org/node-js/jwt-authentication-with-refresh-tokens/
Note:
For JWT refresh tokens needed of users to not have to log in again. 

Author: Zenifra (not exact author name given)
Title: Can You Put Your Database on Github?
Retrieved on 11/28/2026 from https://www.zenifra.com/en/blog/banco-de-dados-no-github
Note:
Used as a way to help guideme on requirements, tips, and other necessities. 
*/

--Notes form our phases for the database:
-- PostgreSQL schema for CPSC 354-355 Hive Up study app
-- said in our document that passwords are hashed with bcrypt by Spring Boot before insert.
-- Takes in username/passwords.
-- Takes in interests 
-- Connects recommendations 

/*
Do we need a dedictated server?
---> no it will run local 

Connect Springboot to the database. 
*/


BEGIN; --I may have to remove this for flyway after researching springboot.

-- Case-insensitive text type (used for email and username)
CREATE EXTENSION IF NOT EXISTS citext;


-- account workings 

-- Registered users (students and admins)
CREATE TABLE users (
    user_id        INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username       CITEXT UNIQUE NOT NULL,
    email          CITEXT UNIQUE NOT NULL,
    password_hash  TEXT NOT NULL,
    role           VARCHAR(10) NOT NULL DEFAULT 'student'
                   CHECK (role IN ('student', 'admin')),
    status         VARCHAR(10) NOT NULL DEFAULT 'active'
                   CHECK (status IN ('active', 'suspended', 'deleted')),
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_login_at  TIMESTAMPTZ,
    -- KU emails only
    CONSTRAINT ku_email_only CHECK (email ~* '^[^@]+@live\.kutztown\.edu$')
);

-- Email verification tokens
CREATE TABLE email_verifications (
    token       TEXT PRIMARY KEY,
    user_id     INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    expires_at  TIMESTAMPTZ NOT NULL,
    used_at     TIMESTAMPTZ
);

CREATE TABLE password_resets (
    token       TEXT PRIMARY KEY,
    user_id     INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    expires_at  TIMESTAMPTZ NOT NULL,
    used_at     TIMESTAMPTZ
);

-- JWT refresh tokens
CREATE TABLE refresh_tokens ( -- JWT refresh tokens
    token_hash  TEXT PRIMARY KEY,
    user_id     INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    expires_at  TIMESTAMPTZ NOT NULL,
    revoked_at  TIMESTAMPTZ
);


CREATE TABLE profiles ( -- details of the profile that is shown to the other users
    user_id             INT PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
    display_name        VARCHAR(100),
    class_year          VARCHAR(10)
                        CHECK (class_year IN ('freshman','sophomore','junior','senior','graduate')),
    bio                 TEXT,
    profile_picture_url TEXT,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE user_settings (
    user_id         INT PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
    notify_messages BOOLEAN NOT NULL DEFAULT TRUE,
    notify_groups   BOOLEAN NOT NULL DEFAULT TRUE,
    notify_projects BOOLEAN NOT NULL DEFAULT FALSE
);


-- preference workings for profile 

-- Selectable options, grouped by category
CREATE TABLE preferences (
    preference_id   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category        VARCHAR(20) NOT NULL
                    CHECK (category IN ('major','course','learning_style',
                                        'goal','social_level','location','skill','schedule')),
    preference_name VARCHAR(100) NOT NULL,
    UNIQUE (category, preference_name)
);

-- Which preferences each user picked
CREATE TABLE user_preferences (
    user_id       INT REFERENCES users(user_id) ON DELETE CASCADE,
    preference_id INT REFERENCES preferences(preference_id) ON DELETE CASCADE,
    kind          VARCHAR(10) NOT NULL DEFAULT 'self' CHECK (kind IN ('self', 'wanted')),
    PRIMARY KEY (user_id, preference_id, kind)
);


-- managing the study groups 

CREATE TABLE study_groups (
    group_id         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name             VARCHAR(100) NOT NULL,
    description      TEXT,
    creator_id       INT NOT NULL REFERENCES users(user_id),
    max_members      SMALLINT NOT NULL DEFAULT 10 CHECK (max_members BETWEEN 2 AND 10),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_activity_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Group membership
CREATE TABLE group_members (
    group_id  INT REFERENCES study_groups(group_id) ON DELETE CASCADE,
    user_id   INT REFERENCES users(user_id) ON DELETE CASCADE,
    role      VARCHAR(10) NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'member')),
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (group_id, user_id)
);

-- Tags describing a group (used for recommendations)
CREATE TABLE group_preferences (
    group_id      INT REFERENCES study_groups(group_id) ON DELETE CASCADE,
    preference_id INT REFERENCES preferences(preference_id) ON DELETE CASCADE,
    PRIMARY KEY (group_id, preference_id)
);

-- Blocks joins once a group is full (locks the row to avoid race conditions)
CREATE FUNCTION enforce_group_cap() RETURNS trigger AS $$
DECLARE
    cap INT;
    cnt INT;
BEGIN
    SELECT max_members INTO cap FROM study_groups
    WHERE group_id = NEW.group_id FOR UPDATE;

    SELECT COUNT(*) INTO cnt FROM group_members WHERE group_id = NEW.group_id;

    IF cnt >= cap THEN
        RAISE EXCEPTION 'Study group is full';
    END IF;
    RETURN NEW;
END
$$ LANGUAGE plpgsql;

CREATE TRIGGER group_cap
BEFORE INSERT ON group_members
FOR EACH ROW EXECUTE FUNCTION enforce_group_cap();


--for the project part of the app

CREATE TABLE projects ( -- for postings 
    project_id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    poster_id        INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    title            VARCHAR(150) NOT NULL,
    description      TEXT,
    help_needed      TEXT,
    survey_url       TEXT,
    format           VARCHAR(10) CHECK (format IN ('in_person', 'online')),
    time_commitment  VARCHAR(50),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_activity_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at       TIMESTAMPTZ
);

CREATE TABLE project_preferences ( -- needed tags for projects
    project_id    INT REFERENCES projects(project_id) ON DELETE CASCADE,
    preference_id INT REFERENCES preferences(preference_id) ON DELETE CASCADE,
    PRIMARY KEY (project_id, preference_id)
);

CREATE TABLE project_follows (
    project_id INT REFERENCES projects(project_id) ON DELETE CASCADE,
    user_id    INT REFERENCES users(user_id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (project_id, user_id)
);


--for discussions posts 

CREATE TABLE discussion_posts (-- Discussion threads/announcements
    post_id         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    author_id       INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    title           VARCHAR(150) NOT NULL,
    body            TEXT NOT NULL,
    course_id       INT REFERENCES preferences(preference_id) ON DELETE SET NULL,
    is_announcement BOOLEAN NOT NULL DEFAULT FALSE,  -- admin-only (enforced in backend)
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at      TIMESTAMPTZ
);


CREATE TABLE comments (-- handles the comments to discussion posts 
    comment_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    post_id    INT NOT NULL REFERENCES discussion_posts(post_id) ON DELETE CASCADE,
    author_id  INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    body       TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE post_likes (
    post_id    INT REFERENCES discussion_posts(post_id) ON DELETE CASCADE,
    user_id    INT REFERENCES users(user_id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (post_id, user_id)
);


--for messaging 

CREATE TABLE conversations ( -- For the private or group chat
    conversation_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    type            VARCHAR(10) NOT NULL CHECK (type IN ('direct', 'group')),
    group_id        INT REFERENCES study_groups(group_id) ON DELETE CASCADE,
    project_id      INT REFERENCES projects(project_id) ON DELETE CASCADE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (group_id IS NULL OR project_id IS NULL)
);


CREATE TABLE conversation_participants ( -- who is in the group chats 
    conversation_id INT REFERENCES conversations(conversation_id) ON DELETE CASCADE,
    user_id         INT REFERENCES users(user_id) ON DELETE CASCADE,
    joined_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (conversation_id, user_id)
);


CREATE TABLE messages ( --chat history. unsure if I should add at this stage
    message_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    conversation_id INT NOT NULL REFERENCES conversations(conversation_id) ON DELETE CASCADE,
    sender_id       INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    body            TEXT NOT NULL,
    sent_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at      TIMESTAMPTZ
);



CREATE TABLE user_blocks (--for blocking other users 
    blocker_id INT REFERENCES users(user_id) ON DELETE CASCADE,
    blocked_id INT REFERENCES users(user_id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (blocker_id, blocked_id),
    CHECK (blocker_id <> blocked_id)
);

CREATE TABLE reports ( -- handles the reports made  by the user 
    report_id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reporter_id        INT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    reported_user_id   INT REFERENCES users(user_id) ON DELETE CASCADE,
    discussion_post_id INT REFERENCES discussion_posts(post_id) ON DELETE CASCADE,
    comment_id         INT REFERENCES comments(comment_id) ON DELETE CASCADE,
    message_id         BIGINT REFERENCES messages(message_id) ON DELETE CASCADE,
    project_id         INT REFERENCES projects(project_id) ON DELETE CASCADE,
    group_id           INT REFERENCES study_groups(group_id) ON DELETE CASCADE,
    reason             VARCHAR(30) NOT NULL
                       CHECK (reason IN ('harassment','spam','inappropriate','other')),
    details            TEXT,
    status             VARCHAR(10) NOT NULL DEFAULT 'pending'
                       CHECK (status IN ('pending','dismissed','actioned')),
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT exactly_one_target CHECK (
        (reported_user_id   IS NOT NULL)::int +
        (discussion_post_id IS NOT NULL)::int +
        (comment_id         IS NOT NULL)::int +
        (message_id         IS NOT NULL)::int +
        (project_id         IS NOT NULL)::int +
        (group_id           IS NOT NULL)::int = 1
    )
);

CREATE TABLE moderation_actions ( -- mod logging of report 
    action_id  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    report_id  INT NOT NULL REFERENCES reports(report_id) ON DELETE CASCADE,
    admin_id   INT NOT NULL REFERENCES users(user_id),
    action     VARCHAR(20) NOT NULL
               CHECK (action IN ('dismiss','remove_content','warn','suspend_user')),
    notes      TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE issue_reports (
    issue_id   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id    INT REFERENCES users(user_id) ON DELETE SET NULL,
    message    TEXT NOT NULL,
    status     VARCHAR(10) NOT NULL DEFAULT 'open'
               CHECK (status IN ('open', 'resolved')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);


--section is for needed indexes 

CREATE INDEX idx_user_prefs_pref    ON user_preferences(preference_id);
CREATE INDEX idx_group_members_user ON group_members(user_id);
CREATE INDEX idx_group_prefs_pref   ON group_preferences(preference_id);
CREATE INDEX idx_projects_created   ON projects(created_at DESC);
CREATE INDEX idx_posts_created      ON discussion_posts(created_at DESC);
CREATE INDEX idx_comments_post      ON comments(post_id, created_at);
CREATE INDEX idx_messages_conv_time ON messages(conversation_id, sent_at);
CREATE INDEX idx_participants_user  ON conversation_participants(user_id);
CREATE INDEX idx_reports_status     ON reports(status);
CREATE INDEX idx_refresh_user       ON refresh_tokens(user_id);
CREATE INDEX idx_project_follows_user ON project_follows(user_id);




CREATE FUNCTION touch_group_activity() RETURNS trigger AS $$ -- show study group is active due to messaging?
BEGIN
    UPDATE study_groups g
    SET last_activity_at = now()
    FROM conversations c
    WHERE c.conversation_id = NEW.conversation_id
      AND c.group_id = g.group_id;
    RETURN NEW;
END
$$ LANGUAGE plpgsql;

CREATE TRIGGER messages_touch_group
AFTER INSERT ON messages
FOR EACH ROW EXECUTE FUNCTION touch_group_activity();



-- Be used with Spring @Scheduled or pg_cron?
CREATE FUNCTION run_retention_cleanup() RETURNS void AS $$ -- deletes projects after 3 months, groups after 1 month inactive due to clutter 
BEGIN
    DELETE FROM projects      WHERE created_at < now() - INTERVAL '3 months';
    DELETE FROM study_groups  WHERE last_activity_at < now() - INTERVAL '1 month';
    DELETE FROM email_verifications WHERE expires_at < now();
    DELETE FROM password_resets     WHERE expires_at < now();
    DELETE FROM refresh_tokens      WHERE expires_at < now();
END
$$ LANGUAGE plpgsql;


--for the match making 

-- Similar users, scored by shared preferences / total distinct preferences.
-- Usage: SELECT * FROM match_users(1);
CREATE FUNCTION match_users(p_user_id INT, p_limit INT DEFAULT 20)
RETURNS TABLE (user_id INT, username CITEXT, shared_count BIGINT, score NUMERIC) AS $$
    WITH mine AS (
        SELECT preference_id FROM user_preferences WHERE user_preferences.user_id = p_user_id AND user_preferences.kind = 'self'
    ),
    cand AS (
        SELECT up.user_id,
               COUNT(*)               AS their_total,
               COUNT(m.preference_id) AS shared
        FROM user_preferences up
        LEFT JOIN mine m ON m.preference_id = up.preference_id
        WHERE up.user_id <> p_user_id AND up.kind = 'self'
        GROUP BY up.user_id
    )
    SELECT u.user_id,
           u.username,
           c.shared,
           ROUND(c.shared::numeric /
                 ((SELECT COUNT(*) FROM mine) + c.their_total - c.shared), 2)
    FROM cand c
    JOIN users u ON u.user_id = c.user_id
    WHERE c.shared > 0
      AND u.status = 'active'
      AND NOT EXISTS (   -- skip blocked users in either direction
          SELECT 1 FROM user_blocks b
          WHERE (b.blocker_id = p_user_id AND b.blocked_id = u.user_id)
             OR (b.blocker_id = u.user_id AND b.blocked_id = p_user_id))
    ORDER BY 4 DESC, 3 DESC
    LIMIT p_limit;
$$ LANGUAGE sql STABLE;

-- Recommended study groups (skips full groups and ones the user is in).
-- Users with no preferences get the newest groups.
-- Usage: SELECT * FROM recommend_groups(1);
CREATE FUNCTION recommend_groups(p_user_id INT, p_limit INT DEFAULT 20)
RETURNS TABLE (group_id INT, name VARCHAR, shared_count BIGINT, member_count BIGINT, max_members SMALLINT) AS $$
    SELECT g.group_id,
           g.name,
           COUNT(DISTINCT up.preference_id) AS shared_count,
           (SELECT COUNT(*) FROM group_members gm WHERE gm.group_id = g.group_id),
           g.max_members
    FROM study_groups g
    LEFT JOIN group_preferences gp ON gp.group_id = g.group_id
    LEFT JOIN user_preferences up
           ON up.preference_id = gp.preference_id
          AND up.user_id = p_user_id
    WHERE NOT EXISTS (SELECT 1 FROM group_members gm
                      WHERE gm.group_id = g.group_id AND gm.user_id = p_user_id)
      AND (SELECT COUNT(*) FROM group_members gm WHERE gm.group_id = g.group_id) < g.max_members
    GROUP BY g.group_id, g.name, g.max_members, g.created_at
    ORDER BY shared_count DESC, g.created_at DESC
    LIMIT p_limit;
$$ LANGUAGE sql STABLE;

CREATE FUNCTION relevant_posts(p_user_id INT, p_limit INT DEFAULT 20)
RETURNS TABLE (post_id INT, title VARCHAR, relevance BIGINT) AS $$
    SELECT d.post_id,
           d.title,
           COUNT(up.preference_id)
    FROM discussion_posts d
    LEFT JOIN user_preferences up
           ON up.preference_id = d.course_id
          AND up.user_id = p_user_id
          AND up.kind = 'self'
    WHERE d.deleted_at IS NULL
    GROUP BY d.post_id, d.title, d.created_at
    ORDER BY 3 DESC, d.created_at DESC
    LIMIT p_limit;
$$ LANGUAGE sql STABLE;

/*
-- test data 
-- Covers several majors and courses so anyone can test, not just one class.
-- Users: admin, alice (CS), bob (CS), carmen (Biology), frank (Biology),
--        emma (Psychology), dev (no preferences, to test new users)

INSERT INTO preferences (category, preference_name) VALUES
    ('major',          'Computer Science'),
    ('major',          'Biology'),
    ('major',          'Psychology'),
    ('major',          'Business'),
    ('major',          'English'),
    ('major',          'Environmental Science'),
    ('course',         'MATH 171'),
    ('course',         'BIOL 110'),
    ('course',         'PSY 100'),
    ('course',         'ENG 101'),
    ('course',         'BUS 101'),
    ('learning_style', 'Writing/Reading'),
    ('learning_style', 'Visual'),
    ('learning_style', 'Auditory'),
    ('goal',           'Exam preparation'),
    ('goal',           'Body doubling'),
    ('social_level',   'Quiet'),
    ('social_level',   'Music'),
    ('social_level',   'Chatty'),
    ('location',       'On Campus'),
    ('location',       'Off Campus'),
    ('location',       'Online'),
    ('skill',          'Code'),
    ('skill',          'Art'),
    ('schedule',       'Morning'),
    ('schedule',       'Afternoon'),
    ('schedule',       'Night');

-- Placeholder hashes only; real ones come from bcrypt in Spring Boot
INSERT INTO users (username, email, password_hash, role, email_verified) VALUES
    ('admin',  'admin@live.kutztown.edu',  '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'admin',   TRUE),
    ('alice',  'alice@live.kutztown.edu',  '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'student', TRUE),
    ('bob',    'bob@live.kutztown.edu',    '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'student', TRUE),
    ('carmen', 'carmen@live.kutztown.edu', '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'student', TRUE),
    ('frank',  'frank@live.kutztown.edu',  '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'student', TRUE),
    ('emma',   'emma@live.kutztown.edu',   '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'student', TRUE),
    ('dev',    'dev@live.kutztown.edu',    '$2b$12$placeholderplaceholderplaceholderplaceholderplacehold', 'student', TRUE);

INSERT INTO profiles (user_id, display_name, class_year)
SELECT user_id, initcap(username), 'junior' FROM users WHERE role = 'student';

-- Preferences per user (dev has none on purpose)
INSERT INTO user_preferences (user_id, preference_id)
SELECT u.user_id, p.preference_id
FROM (VALUES
        ('alice',  'Computer Science'), ('alice',  'MATH 171'), ('alice',  'Visual'),          ('alice',  'Exam preparation'),
        ('bob',    'Computer Science'), ('bob',    'MATH 171'), ('bob',    'Writing/Reading'), ('bob',    'Exam preparation'),
        ('carmen', 'Biology'),          ('carmen', 'BIOL 110'), ('carmen', 'Visual'),          ('carmen', 'Quiet'),
        ('frank',  'Biology'),          ('frank',  'BIOL 110'), ('frank',  'Auditory'),
        ('emma',   'Psychology'),       ('emma',   'PSY 100'),  ('emma',   'Visual'),          ('emma',   'Quiet')
     ) AS v(username, pref_name)
JOIN users u       ON u.username = v.username
JOIN preferences p ON p.preference_name = v.pref_name;

-- Two study groups, each with its owner as the first member
INSERT INTO study_groups (name, description, creator_id)
SELECT 'Calculus Exam Prep', 'Practice problems before exams', user_id FROM users WHERE username = 'alice';
INSERT INTO study_groups (name, description, creator_id)
SELECT 'Intro Biology Study Group', 'Weekly review of lecture notes', user_id FROM users WHERE username = 'carmen';

INSERT INTO group_members (group_id, user_id, role)
SELECT g.group_id, g.creator_id, 'owner' FROM study_groups g;

INSERT INTO group_preferences (group_id, preference_id)
SELECT g.group_id, p.preference_id
FROM (VALUES
        ('Calculus Exam Prep',        'MATH 171'),
        ('Calculus Exam Prep',        'Exam preparation'),
        ('Intro Biology Study Group', 'BIOL 110'),
        ('Intro Biology Study Group', 'Visual')
     ) AS v(group_name, pref_name)
JOIN study_groups g ON g.name = v.group_name
JOIN preferences p  ON p.preference_name = v.pref_name;

-- A project posting
INSERT INTO projects (poster_id, title, description, help_needed)
SELECT user_id, 'Short film needs actors', 'Filming a 5-minute film for a class this spring.', 'Actors'
FROM users WHERE username = 'dev';

-- An announcement and a tip
INSERT INTO discussion_posts (author_id, title, body, is_announcement)
SELECT user_id, 'Welcome to Hive Up', 'Find study groups and share tips here.', TRUE
FROM users WHERE username = 'admin';
INSERT INTO discussion_posts (author_id, title, body)
SELECT user_id, 'Best way to memorize flashcards', 'Try spaced repetition, a little every day.'
FROM users WHERE username = 'emma';

INSERT INTO comments (post_id, author_id, body)
SELECT p.post_id, u.user_id, 'This worked well for me, thanks!'
FROM discussion_posts p, users u
WHERE p.title = 'Best way to memorize flashcards' AND u.username = 'bob';

-- A direct chat between alice and bob with one message
WITH c AS (
    INSERT INTO conversations (type) VALUES ('direct') RETURNING conversation_id
), p AS (
    INSERT INTO conversation_participants (conversation_id, user_id)
    SELECT c.conversation_id, u.user_id FROM c, users u WHERE u.username IN ('alice', 'bob')
)
INSERT INTO messages (conversation_id, sender_id, body)
SELECT c.conversation_id, u.user_id, 'Want to study for Calculus together?'
FROM c, users u WHERE u.username = 'alice';

-- One pending report for the admin to review
INSERT INTO reports (reporter_id, discussion_post_id, reason, details)
SELECT u.user_id, p.post_id, 'spam', 'Sample report for testing'
FROM users u, discussion_posts p
WHERE u.username = 'bob' AND p.title = 'Best way to memorize flashcards';

COMMIT;
*/
