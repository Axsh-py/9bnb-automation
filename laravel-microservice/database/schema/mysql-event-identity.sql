CREATE FUNCTION app_event_name_tokens(event_name LONGTEXT) RETURNS JSON DETERMINISTIC NO SQL
BEGIN
    DECLARE name_tokens JSON;
    DECLARE selected_tokens JSON DEFAULT (JSON_ARRAY());
    DECLARE token_index INT DEFAULT 0;
    DECLARE token_value LONGTEXT;
    SET name_tokens=app_regex_split(timely_identity_text(event_name),'\s+');
    WHILE token_index < COALESCE(JSON_LENGTH(name_tokens),0) DO
        SET token_value=app_json_scalar_text(app_json_get(name_tokens,CAST(token_index AS CHAR)));
        IF CHAR_LENGTH(token_value)>1 AND NOT REGEXP_LIKE(token_value,'^[0-9]+$','c')
            AND token_value NOT IN ('event','evento','concert','concierto','live','tour')
            AND NOT JSON_CONTAINS(selected_tokens,JSON_QUOTE(token_value)) THEN
            SET selected_tokens=JSON_ARRAY_APPEND(selected_tokens,'$',token_value);
        END IF;
        SET token_index=token_index+1;
    END WHILE;
    RETURN selected_tokens;
END$$
CREATE FUNCTION timely_same_event(a JSON, b JSON) RETURNS BOOLEAN DETERMINISTIC NO SQL
BEGIN
    DECLARE a_tokens JSON;
    DECLARE b_tokens JSON;
    DECLARE token_index INT DEFAULT 0;
    DECLARE matching_tokens INT DEFAULT 0;
    SET a_tokens=app_event_name_tokens(app_json_scalar_text(app_json_get(a,'name')));
    SET b_tokens=app_event_name_tokens(app_json_scalar_text(app_json_get(b,'name')));
    WHILE token_index < JSON_LENGTH(a_tokens) DO
        IF JSON_CONTAINS(b_tokens,app_json_get(a_tokens,CAST(token_index AS CHAR))) THEN
            SET matching_tokens=matching_tokens+1;
        END IF;
        SET token_index=token_index+1;
    END WHILE;
    RETURN COALESCE(app_json_get(a,'kind')=CAST('"event"' AS JSON)
        AND app_json_get(b,'kind')=CAST('"event"' AS JSON)
        AND app_json_get(a,'starts_on')=app_json_get(b,'starts_on')
        AND app_json_get(a,'ends_on')=app_json_get(b,'ends_on')
        AND app_json_get(a,'timezone')=app_json_get(b,'timezone')
        AND timely_one_edit_apart(timely_identity_text(app_json_scalar_text(app_json_get(a,'venue'))),timely_identity_text(app_json_scalar_text(app_json_get(b,'venue'))))
        AND (app_json_get(a,'identity')=app_json_get(b,'identity')
            OR (matching_tokens>=2 AND matching_tokens*3>=LEAST(JSON_LENGTH(a_tokens),JSON_LENGTH(b_tokens))*2)),FALSE);
END$$
