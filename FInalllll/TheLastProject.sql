-- Drop the database if it exists and recreate it
DROP DATABASE IF EXISTS UserManagementDB;
CREATE DATABASE UserManagementDB;
USE UserManagementDB;

-- Drop existing procedures to avoid conflicts
DROP PROCEDURE IF EXISTS CheckUserExists;
DROP PROCEDURE IF EXISTS ManageUser;
DROP PROCEDURE IF EXISTS GrantReadPermission;
DROP PROCEDURE IF EXISTS RevokeReadPermission;
DROP PROCEDURE IF EXISTS ShowUserGrants;
DROP PROCEDURE IF EXISTS GetUserActivityLog;

-- Drop the admin_log table if it exists
DROP TABLE IF EXISTS admin_log;

-- Create the admin_log table with JSON support
CREATE TABLE IF NOT EXISTS admin_log (
    id INT AUTO_INCREMENT PRIMARY KEY,
    action JSON, 
    performed_by VARCHAR(50),
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Common Table Expression (CTE) to retrieve user permissions
WITH UserPermissions AS (
    SELECT u.user, u.host, g.privilege_type
    FROM mysql.user u
    LEFT JOIN information_schema.user_privileges g
    ON u.user = g.grantee
)
SELECT * FROM UserPermissions;

-- Stored procedure to check if a user exists
DELIMITER //
CREATE PROCEDURE CheckUserExists(IN userName VARCHAR(50), OUT userExists INT)
BEGIN
    SELECT COUNT(*) INTO userExists FROM mysql.user WHERE user = userName;
END //
DELIMITER ;

-- Stored procedure to display a user's grants
DELIMITER //
CREATE PROCEDURE ShowUserGrants(IN userName VARCHAR(50))
BEGIN
    DECLARE userExists INT;
    
    -- Check if the user exists before fetching grants
    CALL CheckUserExists(userName, userExists);
    
    -- If user does not exist, return an error
    IF userExists = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: User does not exist, cannot show grants.';
    END IF;

    -- If the user exists, fetch their grants
    IF userExists = 1 THEN
        SET @query = CONCAT('SHOW GRANTS FOR "', userName, '"@"localhost"');
        PREPARE stmt FROM @query;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;
    END IF;
END //
DELIMITER ;

-- Stored procedure to create or manage a user
DELIMITER //
CREATE PROCEDURE ManageUser(
    IN userName VARCHAR(50), 
    IN userPass VARCHAR(50), 
    IN hostName VARCHAR(50),
    IN actionType VARCHAR(10)
)
BEGIN
    DECLARE userExists INT;
    
    -- Check if the user exists
    CALL CheckUserExists(userName, userExists);
    
    -- If the user exists, display their current permissions
    IF userExists > 0 THEN
        CALL ShowUserGrants(userName);
    END IF;

    -- Prevent duplicate user creation
    IF userExists > 0 AND actionType = 'create' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: User already exists. Cannot create duplicate users.';
    END IF;
    
    -- Prevent changing password for non-existing users
    IF userExists = 0 AND actionType = 'password' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: User does not exist, cannot change password';
    END IF;
    
    -- Create a new user if it does not exist
    IF userExists = 0 AND actionType = 'create' THEN
        SET @query = CONCAT('CREATE USER "', userName, '"@"', hostName, '" IDENTIFIED BY "', userPass, '"');
        PREPARE stmt FROM @query;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;

        -- Grant read permission by default
        CALL GrantReadPermission(userName, 'UserManagementDB');

        -- Log the action in JSON format
        INSERT INTO admin_log (action, performed_by) 
        VALUES (JSON_OBJECT('event', 'Created user', 'username', userName), 'admin');
    
        -- Return success message
        SELECT CONCAT('User "', userName, '" created successfully.') AS message;
    ELSEIF userExists = 1 AND actionType = 'password' THEN
        -- Change password for existing user
        SET @query = CONCAT('ALTER USER "', userName, '"@"', hostName, '" IDENTIFIED BY "', userPass, '"');
        PREPARE stmt FROM @query;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;
        
        -- Log the action in JSON format
        INSERT INTO admin_log (action, performed_by) 
        VALUES (JSON_OBJECT('event', 'Changed password', 'username', userName), 'admin');
    
        -- Return success message
        SELECT CONCAT('Password for user "', userName, '" updated successfully.') AS message;
    END IF;
END //
DELIMITER ;

-- Stored procedure to grant read-only permissions
DELIMITER //
CREATE PROCEDURE GrantReadPermission(IN userName VARCHAR(50), IN dbName VARCHAR(50))
BEGIN
    SET @query = CONCAT('GRANT SELECT ON ', dbName, '.* TO "', userName, '"@"localhost"');
    PREPARE stmt FROM @query;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
    
    -- Log the action in JSON format
    INSERT INTO admin_log (action, performed_by) 
    VALUES (JSON_OBJECT('event', 'Granted read permission', 'username', userName), 'admin');
END //
DELIMITER ;

-- Stored procedure to revoke read-only permissions
DELIMITER //
CREATE PROCEDURE RevokeReadPermission(IN userName VARCHAR(50), IN dbName VARCHAR(50))
BEGIN
    SET @query = CONCAT('REVOKE SELECT ON ', dbName, '.* FROM "', userName, '"@"localhost"');
    PREPARE stmt FROM @query;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
    
    -- Log the action in JSON format
    INSERT INTO admin_log (action, performed_by) 
    VALUES (JSON_OBJECT('event', 'Revoked read permission', 'username', userName), 'admin');
END //
DELIMITER ;

-- Stored procedure to fetch user activity log
DELIMITER //
CREATE PROCEDURE GetUserActivityLog(IN userName VARCHAR(50))
BEGIN
    SELECT * FROM admin_log 
    WHERE JSON_UNQUOTE(action->>'$.username') = userName
    ORDER BY timestamp DESC;
END //
DELIMITER ;
