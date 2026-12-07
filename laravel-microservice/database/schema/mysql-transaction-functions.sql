DELIMITER $$
CREATE FUNCTION app_transaction_id() RETURNS BIGINT UNSIGNED NOT DETERMINISTIC NO SQL
BEGIN
    IF @app_transaction_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Content writes require a managed application transaction';
    END IF;
    RETURN @app_transaction_id;
END$$
CREATE FUNCTION app_transaction_lock(lock_name LONGTEXT) RETURNS BOOLEAN NOT DETERMINISTIC MODIFIES SQL DATA
BEGIN
    DECLARE current_transaction BIGINT UNSIGNED;
    SET current_transaction=app_transaction_id();
    INSERT INTO app_transaction_locks (lock_key) VALUES (SHA2(lock_name,256))
        ON DUPLICATE KEY UPDATE lock_key=SHA2(lock_name,256);
    RETURN TRUE;
END$$
CREATE TRIGGER seo_plan_transaction_default BEFORE INSERT ON seo_content_plans FOR EACH ROW
BEGIN
    IF NEW.created_txid=0 THEN SET NEW.created_txid=app_transaction_id(); END IF;
END$$
DELIMITER ;
