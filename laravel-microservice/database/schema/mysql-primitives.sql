-- Native MySQL JSON primitives used by the application's database contracts.
-- NO_BACKSLASH_ESCAPES keeps SQL literals independent of connection escaping.
SET SESSION sql_mode = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION,NO_BACKSLASH_ESCAPES';
SET SESSION group_concat_max_len = 67108864;
DELIMITER $$
CREATE FUNCTION app_json_type(doc JSON) RETURNS VARCHAR(10) DETERMINISTIC NO SQL
BEGIN
    RETURN CASE (JSON_TYPE(doc) COLLATE utf8mb4_0900_bin)
        WHEN 'INTEGER' THEN 'number' WHEN 'DOUBLE' THEN 'number' WHEN 'DECIMAL' THEN 'number'
        WHEN 'BOOLEAN' THEN 'boolean' WHEN 'NULL' THEN 'null' WHEN 'ARRAY' THEN 'array'
        WHEN 'OBJECT' THEN 'object' WHEN 'STRING' THEN 'string' ELSE NULL END;
END$$
CREATE FUNCTION app_json_scalar_text(doc JSON) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    IF doc IS NULL OR (JSON_TYPE(doc) COLLATE utf8mb4_0900_bin) = 'NULL' THEN RETURN NULL; END IF;
    RETURN JSON_UNQUOTE(doc);
END$$
CREATE FUNCTION app_json_get(doc JSON, member_name TEXT) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE member_index INT;
    IF doc IS NULL OR member_name IS NULL THEN RETURN NULL; END IF;
    IF (JSON_TYPE(doc) COLLATE utf8mb4_0900_bin) = 'ARRAY' THEN
        IF NOT REGEXP_LIKE(member_name, '^-?[0-9]+$', 'c') THEN RETURN NULL; END IF;
        SET member_index = CAST(member_name AS SIGNED);
        IF member_index < 0 THEN SET member_index = JSON_LENGTH(doc) + member_index; END IF;
        IF member_index < 0 OR member_index >= JSON_LENGTH(doc) THEN RETURN NULL; END IF;
        RETURN JSON_EXTRACT(doc, CONCAT('$[', member_index, ']'));
    END IF;
    IF (JSON_TYPE(doc) COLLATE utf8mb4_0900_bin) <> 'OBJECT' THEN RETURN NULL; END IF;
    RETURN JSON_EXTRACT(doc, CONCAT('$.', JSON_QUOTE(member_name)));
END$$
CREATE FUNCTION app_json_path(doc JSON, members JSON) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE member_index INT DEFAULT 0;
    IF doc IS NULL OR members IS NULL THEN RETURN NULL; END IF;
    WHILE member_index < JSON_LENGTH(members) DO
        SET doc = app_json_get(doc, JSON_UNQUOTE(JSON_EXTRACT(members, CONCAT('$[',member_index,']'))));
        SET member_index = member_index + 1;
    END WHILE;
    RETURN doc;
END$$
CREATE FUNCTION app_json_has_keys(doc JSON, members JSON, require_all BOOLEAN) RETURNS BOOLEAN DETERMINISTIC NO SQL
BEGIN
    DECLARE member_index INT DEFAULT 0;
    DECLARE found_member BOOLEAN;
    DECLARE member_value JSON;
    IF doc IS NULL OR members IS NULL THEN RETURN NULL; END IF;
    WHILE member_index < JSON_LENGTH(members) DO
        SET member_value = JSON_EXTRACT(members, CONCAT('$[',member_index,']'));
        SET found_member = CASE (JSON_TYPE(doc) COLLATE utf8mb4_0900_bin)
            WHEN 'OBJECT' THEN JSON_CONTAINS_PATH(doc, 'one', CONCAT('$.', JSON_QUOTE(JSON_UNQUOTE(member_value))))
            WHEN 'ARRAY' THEN JSON_CONTAINS(doc, member_value)
            ELSE FALSE END;
        IF require_all AND NOT found_member THEN RETURN FALSE; END IF;
        IF NOT require_all AND found_member THEN RETURN TRUE; END IF;
        SET member_index = member_index + 1;
    END WHILE;
    RETURN require_all;
END$$
CREATE FUNCTION app_json_remove(doc JSON, members JSON) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE member_index INT DEFAULT 0;
    DECLARE member_name TEXT;
    IF doc IS NULL OR members IS NULL THEN RETURN NULL; END IF;
    IF (JSON_TYPE(doc) COLLATE utf8mb4_0900_bin) <> 'OBJECT' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'JSON key removal requires an object';
    END IF;
    WHILE member_index < JSON_LENGTH(members) DO
        SET member_name = JSON_UNQUOTE(JSON_EXTRACT(members, CONCAT('$[',member_index,']')));
        SET doc = JSON_REMOVE(doc, CONCAT('$.', JSON_QUOTE(member_name)));
        SET member_index = member_index + 1;
    END WHILE;
    RETURN doc;
END$$
CREATE FUNCTION app_json_concat(first_doc JSON, second_doc JSON) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE member_index INT DEFAULT 0;
    DECLARE members JSON;
    DECLARE member_name TEXT;
    IF first_doc IS NULL OR second_doc IS NULL THEN RETURN NULL; END IF;
    IF (JSON_TYPE(first_doc) COLLATE utf8mb4_0900_bin) = 'OBJECT' AND (JSON_TYPE(second_doc) COLLATE utf8mb4_0900_bin) = 'OBJECT' THEN
        SET members = JSON_KEYS(second_doc);
        WHILE member_index < JSON_LENGTH(members) DO
            SET member_name = JSON_UNQUOTE(JSON_EXTRACT(members, CONCAT('$[',member_index,']')));
            SET first_doc = JSON_SET(first_doc, CONCAT('$.',JSON_QUOTE(member_name)), app_json_get(second_doc,member_name));
            SET member_index = member_index + 1;
        END WHILE;
        RETURN first_doc;
    END IF;
    IF (JSON_TYPE(first_doc) COLLATE utf8mb4_0900_bin) <> 'ARRAY' THEN SET first_doc = JSON_ARRAY(first_doc); END IF;
    IF (JSON_TYPE(second_doc) COLLATE utf8mb4_0900_bin) <> 'ARRAY' THEN SET second_doc = JSON_ARRAY(second_doc); END IF;
    RETURN JSON_MERGE_PRESERVE(first_doc, second_doc);
END$$
CREATE FUNCTION app_json_set(doc JSON, members JSON, replacement JSON) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE member_index INT DEFAULT 0;
    DECLARE path_value LONGTEXT DEFAULT '$';
    DECLARE member_name TEXT;
    DECLARE current_doc JSON;
    IF doc IS NULL OR members IS NULL OR replacement IS NULL THEN RETURN NULL; END IF;
    SET current_doc = doc;
    WHILE member_index < JSON_LENGTH(members) DO
        SET member_name = JSON_UNQUOTE(JSON_EXTRACT(members,CONCAT('$[',member_index,']')));
        IF (JSON_TYPE(current_doc) COLLATE utf8mb4_0900_bin) = 'ARRAY' THEN
            SET path_value = CONCAT(path_value,'[',CAST(member_name AS SIGNED),']');
        ELSE
            SET path_value = CONCAT(path_value,'.',JSON_QUOTE(member_name));
        END IF;
        SET current_doc = app_json_get(current_doc, member_name);
        IF member_index < JSON_LENGTH(members)-1 AND current_doc IS NULL THEN RETURN doc; END IF;
        SET member_index = member_index + 1;
    END WHILE;
    RETURN JSON_SET(doc, path_value, replacement);
END$$
CREATE FUNCTION app_split_part(input_value LONGTEXT, delimiter_value TEXT, field_number INT) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    IF input_value IS NULL OR delimiter_value IS NULL OR field_number IS NULL THEN RETURN NULL; END IF;
    IF field_number = 0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Split field number cannot be zero'; END IF;
    IF delimiter_value = '' THEN RETURN IF(field_number IN (1,-1),input_value,''); END IF;
    IF ABS(field_number) > 1 + (CHAR_LENGTH(input_value)-CHAR_LENGTH(REPLACE(input_value,delimiter_value,'')))/CHAR_LENGTH(delimiter_value) THEN RETURN ''; END IF;
    RETURN SUBSTRING_INDEX(SUBSTRING_INDEX(input_value,delimiter_value,field_number),delimiter_value,IF(field_number>0,-1,1));
END$$
-- Preserve the canonical text used by historical jsonb fingerprints: object keys
-- are ordered by UTF-8 byte length, then bytes; separators include one space.
CREATE FUNCTION app_json_text(doc JSON) RETURNS LONGTEXT DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE pending JSON;
    DECLARE task JSON;
    DECLARE current_doc JSON;
    DECLARE members JSON;
    DECLARE member_name TEXT;
    DECLARE result_text LONGTEXT DEFAULT '';
    DECLARE member_index INT;
    DECLARE task_index INT;
    IF doc IS NULL THEN RETURN NULL; END IF;
    SET pending = JSON_ARRAY(JSON_OBJECT('kind','value','value',doc));
    WHILE JSON_LENGTH(pending) > 0 DO
        SET task_index = JSON_LENGTH(pending)-1;
        SET task = JSON_EXTRACT(pending,CONCAT('$[',task_index,']'));
        SET pending = JSON_REMOVE(pending,CONCAT('$[',task_index,']'));
        IF app_json_scalar_text(JSON_EXTRACT(task,'$.kind')) = 'text' THEN
            SET result_text = CONCAT(result_text,JSON_UNQUOTE(JSON_EXTRACT(task,'$.value')));
        ELSE
            SET current_doc = JSON_EXTRACT(task,'$.value');
            IF (JSON_TYPE(current_doc) COLLATE utf8mb4_0900_bin) = 'ARRAY' THEN
                SET result_text = CONCAT(result_text,'[');
                SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','text','value',']'));
                SET member_index = JSON_LENGTH(current_doc)-1;
                WHILE member_index >= 0 DO
                    SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','value','value',JSON_EXTRACT(current_doc,CONCAT('$[',member_index,']'))));
                    IF member_index > 0 THEN SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','text','value',', ')); END IF;
                    SET member_index = member_index-1;
                END WHILE;
            ELSEIF (JSON_TYPE(current_doc) COLLATE utf8mb4_0900_bin) = 'OBJECT' THEN
                SET members = JSON_ARRAY();
                IF JSON_LENGTH(current_doc) > 0 THEN
                    SELECT JSON_ARRAYAGG(member_key) OVER (ORDER BY OCTET_LENGTH(member_key), CAST(member_key AS BINARY)
                        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
                        INTO members FROM JSON_TABLE(JSON_KEYS(current_doc),'$[*]' COLUMNS(member_key LONGTEXT PATH '$')) AS keys_list LIMIT 1;
                END IF;
                SET result_text = CONCAT(result_text,'{');
                SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','text','value','}'));
                SET member_index = JSON_LENGTH(members)-1;
                WHILE member_index >= 0 DO
                    SET member_name = JSON_UNQUOTE(JSON_EXTRACT(members,CONCAT('$[',member_index,']')));
                    SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','value','value',app_json_get(current_doc,member_name)));
                    SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','text','value',CONCAT(JSON_QUOTE(member_name),': ')));
                    IF member_index > 0 THEN SET pending = JSON_ARRAY_APPEND(pending,'$',JSON_OBJECT('kind','text','value',', ')); END IF;
                    SET member_index = member_index-1;
                END WHILE;
            ELSE
                SET result_text = CONCAT(result_text,CAST(current_doc AS CHAR CHARACTER SET utf8mb4));
            END IF;
        END IF;
    END WHILE;
    RETURN result_text;
END$$
CREATE FUNCTION app_boolean(input_value LONGTEXT) RETURNS BOOLEAN DETERMINISTIC NO SQL
BEGIN
    IF input_value IS NULL THEN RETURN NULL; END IF;
    SET input_value = LOWER(TRIM(input_value));
    IF input_value IN ('true','tru','tr','t','yes','ye','y','on','1') THEN RETURN TRUE; END IF;
    IF input_value IN ('false','fals','fal','fa','f','no','n','off','of','0') THEN RETURN FALSE; END IF;
    SIGNAL SQLSTATE '22018' SET MESSAGE_TEXT = 'Invalid boolean input';
END$$
CREATE FUNCTION app_uuid(input_value LONGTEXT) RETURNS CHAR(36) DETERMINISTIC NO SQL
BEGIN
    IF input_value IS NULL THEN RETURN NULL; END IF;
    IF NOT REGEXP_LIKE(input_value,'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$','i') THEN
        SIGNAL SQLSTATE '22018' SET MESSAGE_TEXT = 'Invalid UUID input';
    END IF;
    RETURN LOWER(input_value);
END$$
CREATE FUNCTION app_geography_text(input_value GEOMETRY) RETURNS CHAR(50) DETERMINISTIC NO SQL
BEGIN
    DECLARE point_hex VARCHAR(50);
    IF input_value IS NULL THEN RETURN NULL; END IF;
    IF ST_SRID(input_value)<>4326 OR ST_GeometryType(input_value)<>'POINT' THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'Expected a WGS84 point';
    END IF;
    SET point_hex=HEX(ST_AsWKB(input_value,'axis-order=long-lat'));
    IF LEFT(point_hex,10)<>'0101000000' THEN SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'Unexpected point byte order'; END IF;
    RETURN CONCAT('0101000020E6100000',SUBSTRING(point_hex,11));
END$$
CREATE FUNCTION app_geography_from_text(input_value LONGTEXT) RETURNS GEOMETRY DETERMINISTIC NO SQL
BEGIN
    IF input_value IS NULL THEN RETURN NULL; END IF;
    IF NOT REGEXP_LIKE(input_value,'^0101000020E6100000[0-9A-F]{32}$','i') THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'Expected a WGS84 point representation';
    END IF;
    RETURN ST_GeomFromWKB(UNHEX(CONCAT('0101000000',SUBSTRING(input_value,19))),4326,'axis-order=long-lat');
END$$
CREATE FUNCTION app_date(input_value LONGTEXT) RETURNS DATE DETERMINISTIC NO SQL
BEGIN
    DECLARE year_value INT;
    DECLARE month_value INT;
    DECLARE day_value INT;
    IF input_value IS NULL THEN RETURN NULL; END IF;
    IF NOT REGEXP_LIKE(input_value,'^[0-9]{4}-[0-9]{2}-[0-9]{2}($|[ T])','c') THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'Invalid calendar date';
    END IF;
    SET year_value=CAST(SUBSTRING(input_value,1,4) AS UNSIGNED);
    SET month_value=CAST(SUBSTRING(input_value,6,2) AS UNSIGNED);
    SET day_value=CAST(SUBSTRING(input_value,9,2) AS UNSIGNED);
    IF year_value<1000 OR month_value NOT BETWEEN 1 AND 12 OR day_value<1
        OR day_value>DAY(LAST_DAY(CONCAT(LEFT(input_value,7),'-01'))) THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'Invalid calendar date';
    END IF;
    RETURN CAST(LEFT(input_value,10) AS DATE);
END$$
CREATE FUNCTION app_timestamp(input_value LONGTEXT) RETURNS DATETIME(6) DETERMINISTIC NO SQL
BEGIN
    DECLARE local_value LONGTEXT;
    DECLARE offset_value VARCHAR(6);
    DECLARE offset_minutes INT DEFAULT 0;
    DECLARE valid_date DATE;
    IF input_value IS NULL THEN RETURN NULL; END IF;
    SET input_value=TRIM(input_value);
    IF CHAR_LENGTH(input_value)=10 THEN RETURN CAST(app_date(input_value) AS DATETIME(6)); END IF;
    IF NOT REGEXP_LIKE(input_value,'^[0-9]{4}-[0-9]{2}-[0-9]{2}[ T][0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,6})?(Z|[+-][0-9]{2}:[0-9]{2})?$','c') THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'Invalid timestamp';
    END IF;
    SET valid_date=app_date(input_value);
    IF CAST(SUBSTRING(input_value,12,2) AS UNSIGNED)>23 OR CAST(SUBSTRING(input_value,15,2) AS UNSIGNED)>59
        OR CAST(SUBSTRING(input_value,18,2) AS UNSIGNED)>59 THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'Invalid timestamp';
    END IF;
    SET local_value=REPLACE(input_value,'T',' ');
    IF RIGHT(local_value,1)='Z' THEN SET local_value=LEFT(local_value,CHAR_LENGTH(local_value)-1);
    ELSEIF REGEXP_LIKE(RIGHT(local_value,6),'^[+-][0-9]{2}:[0-9]{2}$','c') THEN
        SET offset_value=RIGHT(local_value,6);
        IF CAST(SUBSTRING(offset_value,2,2) AS UNSIGNED)>15 OR CAST(SUBSTRING(offset_value,5,2) AS UNSIGNED)>59 THEN
            SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'Invalid timestamp offset';
        END IF;
        SET offset_minutes=(CAST(SUBSTRING(offset_value,2,2) AS SIGNED)*60+CAST(SUBSTRING(offset_value,5,2) AS SIGNED))*IF(LEFT(offset_value,1)='-',-1,1);
        SET local_value=LEFT(local_value,CHAR_LENGTH(local_value)-6);
    END IF;
    RETURN TIMESTAMPADD(MINUTE,-offset_minutes,CAST(local_value AS DATETIME(6)));
END$$
CREATE FUNCTION app_epoch(input_value DATETIME(6)) RETURNS DECIMAL(20,6) DETERMINISTIC NO SQL
BEGIN
    RETURN TIMESTAMPDIFF(MICROSECOND,CAST('1970-01-01 00:00:00' AS DATETIME(6)),input_value)/1000000;
END$$
CREATE FUNCTION app_local_time(input_value DATETIME(6), zone_name VARCHAR(64)) RETURNS DATETIME(6) NOT DETERMINISTIC NO SQL
BEGIN
    DECLARE converted_value DATETIME(6);
    IF input_value IS NULL OR zone_name IS NULL THEN RETURN NULL; END IF;
    SET converted_value=CONVERT_TZ(input_value,'+00:00',zone_name);
    IF converted_value IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'Timezone is unavailable; current timezone tables are required';
    END IF;
    RETURN converted_value;
END$$
CREATE FUNCTION app_json_boolean(input_value JSON) RETURNS BOOLEAN DETERMINISTIC NO SQL
BEGIN
    RETURN app_boolean(app_json_scalar_text(input_value));
END$$
CREATE FUNCTION app_integer(input_value LONGTEXT, integer_type VARCHAR(16)) RETURNS BIGINT DETERMINISTIC NO SQL
BEGIN
    DECLARE number_value DECIMAL(65,0);
    IF input_value IS NULL THEN RETURN NULL; END IF;
    SET input_value = TRIM(input_value);
    IF NOT REGEXP_LIKE(input_value,'^[+-]?[0-9]+$','c') OR CHAR_LENGTH(input_value)>21 THEN
        SIGNAL SQLSTATE '22018' SET MESSAGE_TEXT = 'Invalid integer input';
    END IF;
    SET number_value = CAST(input_value AS DECIMAL(65,0));
    IF number_value < -9223372036854775808 OR number_value > 9223372036854775807
        OR (integer_type IN ('int','integer') AND (number_value < -2147483648 OR number_value > 2147483647))
        OR (integer_type='smallint' AND (number_value < -32768 OR number_value > 32767)) THEN
        SIGNAL SQLSTATE '22003' SET MESSAGE_TEXT = 'Integer is outside its allowed range';
    END IF;
    RETURN number_value;
END$$
CREATE FUNCTION app_trim(input_value LONGTEXT, trim_characters TEXT, trim_side VARCHAR(8)) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    IF input_value IS NULL OR trim_characters IS NULL THEN RETURN NULL; END IF;
    IF trim_side IN ('BOTH','LEADING') THEN
        WHILE CHAR_LENGTH(input_value)>0 AND LOCATE(LEFT(input_value,1) COLLATE utf8mb4_0900_bin,trim_characters COLLATE utf8mb4_0900_bin)>0 DO
            SET input_value=SUBSTRING(input_value,2);
        END WHILE;
    END IF;
    IF trim_side IN ('BOTH','TRAILING') THEN
        WHILE CHAR_LENGTH(input_value)>0 AND LOCATE(RIGHT(input_value,1) COLLATE utf8mb4_0900_bin,trim_characters COLLATE utf8mb4_0900_bin)>0 DO
            SET input_value=LEFT(input_value,CHAR_LENGTH(input_value)-1);
        END WHILE;
    END IF;
    RETURN input_value;
END$$
CREATE FUNCTION app_json_array_aggregate(encoded_values LONGTEXT, expected_count BIGINT, expected_bytes BIGINT) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE document_value LONGTEXT;
    IF expected_count = 0 THEN RETURN NULL; END IF;
    IF encoded_values IS NULL OR OCTET_LENGTH(encoded_values) <> expected_bytes THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'JSON aggregation was truncated';
    END IF;
    SET document_value = CONCAT('[',encoded_values,']');
    IF NOT JSON_VALID(document_value) OR JSON_LENGTH(document_value) <> expected_count THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'JSON aggregation lost an element';
    END IF;
    RETURN CAST(document_value AS JSON);
END$$
CREATE FUNCTION app_text_aggregate(encoded_values LONGTEXT, expected_bytes BIGINT) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    IF encoded_values IS NOT NULL AND OCTET_LENGTH(encoded_values) <> expected_bytes THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Text aggregation was truncated';
    END IF;
    RETURN encoded_values;
END$$
CREATE FUNCTION app_json_unique(values_json JSON) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE value_index INT DEFAULT 0;
    DECLARE result_json JSON DEFAULT (JSON_ARRAY());
    DECLARE current_value JSON;
    DECLARE seen JSON DEFAULT (JSON_OBJECT());
    DECLARE value_key VARCHAR(70);
    IF values_json IS NULL THEN RETURN NULL; END IF;
    WHILE value_index < JSON_LENGTH(values_json) DO
        SET current_value=app_json_get(values_json,CAST(value_index AS CHAR));
        SET value_key=CONCAT('$."',SHA2(app_json_text(current_value),256),'"');
        IF NOT JSON_CONTAINS_PATH(seen,'one',value_key) THEN
            SET result_json=JSON_ARRAY_APPEND(result_json,'$',current_value);
            SET seen=JSON_SET(seen,value_key,TRUE);
        END IF;
        SET value_index=value_index+1;
    END WHILE;
    RETURN result_json;
END$$
CREATE FUNCTION app_json_pairs(input_value JSON) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE result_json JSON DEFAULT (JSON_ARRAY());
    DECLARE key_list JSON;
    DECLARE key_name LONGTEXT;
    DECLARE key_index INT DEFAULT 0;
    IF input_value IS NULL THEN RETURN JSON_ARRAY(); END IF;
    IF app_json_type(input_value)<>'object' THEN SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'Object iteration requires an object'; END IF;
    SET key_list=JSON_KEYS(input_value);
    WHILE key_index < JSON_LENGTH(key_list) DO
        SET key_name=app_json_scalar_text(app_json_get(key_list,CAST(key_index AS CHAR)));
        SET result_json=JSON_ARRAY_APPEND(result_json,'$',JSON_OBJECT('key',key_name,'value',app_json_get(input_value,key_name)));
        SET key_index=key_index+1;
    END WHILE;
    RETURN result_json;
END$$
CREATE FUNCTION app_https_host(input_value LONGTEXT) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    IF input_value IS NULL OR NOT REGEXP_LIKE(input_value,'^https://[^/]+','c') THEN RETURN NULL; END IF;
    RETURN SUBSTRING_INDEX(SUBSTRING(input_value,9),'/',1);
END$$
CREATE FUNCTION app_translate(input_value LONGTEXT, source_characters TEXT, target_characters TEXT) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    DECLARE character_index INT DEFAULT 1;
    DECLARE target_index INT;
    DECLARE current_character VARCHAR(4);
    DECLARE translated LONGTEXT DEFAULT '';
    IF input_value IS NULL OR source_characters IS NULL OR target_characters IS NULL THEN RETURN NULL; END IF;
    WHILE character_index <= CHAR_LENGTH(input_value) DO
        SET current_character = SUBSTRING(input_value,character_index,1);
        SET target_index = LOCATE(current_character COLLATE utf8mb4_0900_bin,source_characters COLLATE utf8mb4_0900_bin);
        SET translated = CONCAT(translated,IF(target_index=0,current_character,SUBSTRING(target_characters,target_index,1)));
        SET character_index = character_index+1;
    END WHILE;
    RETURN translated;
END$$
CREATE FUNCTION app_regex_split(input_value LONGTEXT, delimiter_pattern TEXT) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE parts JSON DEFAULT (JSON_ARRAY());
    DECLARE part_start INT DEFAULT 1;
    DECLARE delimiter_start INT;
    DECLARE delimiter_end INT;
    IF input_value IS NULL OR delimiter_pattern IS NULL THEN RETURN NULL; END IF;
    split_loop: LOOP
        SET delimiter_start = REGEXP_INSTR(input_value,delimiter_pattern,part_start,1,0,'c');
        IF delimiter_start = 0 THEN
            SET parts = JSON_ARRAY_APPEND(parts,'$',SUBSTRING(input_value,part_start));
            LEAVE split_loop;
        END IF;
        SET delimiter_end = REGEXP_INSTR(input_value,delimiter_pattern,part_start,1,1,'c');
        IF delimiter_end <= delimiter_start THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A token separator must consume characters';
        END IF;
        SET parts = JSON_ARRAY_APPEND(parts,'$',SUBSTRING(input_value,part_start,delimiter_start-part_start));
        SET part_start = delimiter_end;
        IF part_start > CHAR_LENGTH(input_value) THEN
            SET parts = JSON_ARRAY_APPEND(parts,'$','');
            LEAVE split_loop;
        END IF;
    END LOOP;
    RETURN parts;
END$$
CREATE FUNCTION app_array_join(values_json JSON, separator_value TEXT) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    DECLARE value_index INT DEFAULT 0;
    DECLARE result_text LONGTEXT DEFAULT '';
    DECLARE value_text LONGTEXT;
    DECLARE has_value BOOLEAN DEFAULT FALSE;
    IF values_json IS NULL OR separator_value IS NULL THEN RETURN NULL; END IF;
    WHILE value_index < JSON_LENGTH(values_json) DO
        SET value_text = app_json_scalar_text(app_json_get(values_json,CAST(value_index AS CHAR)));
        IF value_text IS NOT NULL THEN
            SET result_text = CONCAT(result_text,IF(has_value,separator_value,''),value_text);
            SET has_value = TRUE;
        END IF;
        SET value_index = value_index+1;
    END WHILE;
    RETURN result_text;
END$$
CREATE FUNCTION app_integer_series(first_number INT, last_number INT) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE result_values JSON DEFAULT (JSON_ARRAY());
    IF first_number IS NULL OR last_number IS NULL THEN RETURN JSON_ARRAY(); END IF;
    IF last_number-first_number > 65535 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Series exceeds the content input bound'; END IF;
    WHILE first_number <= last_number DO
        SET result_values = JSON_ARRAY_APPEND(result_values,'$',first_number);
        SET first_number = first_number+1;
    END WHILE;
    RETURN result_values;
END$$
CREATE FUNCTION app_format(pattern_value TEXT, values_json JSON) RETURNS LONGTEXT DETERMINISTIC NO SQL
BEGIN
    DECLARE character_index INT DEFAULT 1;
    DECLARE value_index INT DEFAULT 0;
    DECLARE result_text LONGTEXT DEFAULT '';
    DECLARE current_character VARCHAR(4);
    IF pattern_value IS NULL THEN RETURN NULL; END IF;
    WHILE character_index <= CHAR_LENGTH(pattern_value) DO
        SET current_character = SUBSTRING(pattern_value,character_index,1);
        IF current_character = '%' THEN
            SET character_index = character_index+1;
            SET current_character = SUBSTRING(pattern_value,character_index,1);
            IF current_character = 's' THEN
                IF value_index >= JSON_LENGTH(values_json) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Format argument is missing'; END IF;
                SET result_text = CONCAT(result_text,COALESCE(app_json_scalar_text(app_json_get(values_json,CAST(value_index AS CHAR))),''));
                SET value_index = value_index+1;
            ELSEIF current_character = '%' THEN
                SET result_text = CONCAT(result_text,'%');
            ELSE
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unsupported content format placeholder';
            END IF;
        ELSE
            SET result_text = CONCAT(result_text,current_character);
        END IF;
        SET character_index = character_index+1;
    END WHILE;
    RETURN result_text;
END$$
DELIMITER ;
