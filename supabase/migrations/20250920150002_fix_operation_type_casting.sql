-- Fix operation type casting issue in activity logs
-- The operation column expects operation_type enum, not TEXT

-- First, let's check what operation_type enum values exist and create if needed
DO $$
BEGIN
    -- Check if operation_type enum exists
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'operation_type') THEN
        -- Create the enum if it doesn't exist
        CREATE TYPE operation_type AS ENUM ('INSERT', 'UPDATE', 'DELETE');
    ELSE
        -- If enum exists, ensure it has all required values
        BEGIN
            ALTER TYPE operation_type ADD VALUE IF NOT EXISTS 'INSERT';
        EXCEPTION WHEN duplicate_object THEN
            -- Value already exists, ignore
        END;
        
        BEGIN
            ALTER TYPE operation_type ADD VALUE IF NOT EXISTS 'UPDATE';
        EXCEPTION WHEN duplicate_object THEN
            -- Value already exists, ignore
        END;
        
        BEGIN
            ALTER TYPE operation_type ADD VALUE IF NOT EXISTS 'DELETE';
        EXCEPTION WHEN duplicate_object THEN
            -- Value already exists, ignore
        END;
    END IF;
END $$;

-- Drop existing triggers first
DROP TRIGGER IF EXISTS users_activity_log_trigger ON users;
DROP TRIGGER IF EXISTS announcements_activity_log_trigger ON announcements;
DROP TRIGGER IF EXISTS albums_activity_log_trigger ON albums;
DROP TRIGGER IF EXISTS financial_records_activity_log_trigger ON financial_records;
DROP TRIGGER IF EXISTS payment_records_activity_log_trigger ON payment_records;
DROP TRIGGER IF EXISTS positions_activity_log_trigger ON positions;
DROP TRIGGER IF EXISTS app_settings_activity_log_trigger ON app_settings;
DROP TRIGGER IF EXISTS push_subscriptions_activity_log_trigger ON push_subscriptions;

-- Replace the log_activity function with proper type casting
CREATE OR REPLACE FUNCTION log_activity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    user_context RECORD;
    record_id_value TEXT;
    changed_fields_array TEXT[];
    user_info_json JSONB;
    operation_enum operation_type;
BEGIN
    -- Get user context
    SELECT * INTO user_context FROM get_current_user_context();
    
    -- Convert TG_OP to proper enum type
    CASE TG_OP
        WHEN 'INSERT' THEN operation_enum := 'INSERT'::operation_type;
        WHEN 'UPDATE' THEN operation_enum := 'UPDATE'::operation_type;
        WHEN 'DELETE' THEN operation_enum := 'DELETE'::operation_type;
        ELSE operation_enum := 'UPDATE'::operation_type; -- fallback
    END CASE;
    
    -- Determine record ID based on table structure and operation
    IF TG_OP = 'DELETE' THEN
        -- For DELETE, use OLD record - all tables have 'id' field
        record_id_value := OLD.id::TEXT;
    ELSE
        -- For INSERT/UPDATE, use NEW record - all tables have 'id' field
        record_id_value := NEW.id::TEXT;
    END IF;
    
    -- Build user info JSON if user context exists
    IF user_context.user_id IS NOT NULL THEN
        SELECT jsonb_build_object(
            'user_id', u.id,
            'name', u.name,
            'house_number', u.house_number,
            'role', u.role
        ) INTO user_info_json
        FROM users u 
        WHERE u.id = user_context.user_id;
    END IF;
    
    -- For UPDATE operations, determine changed fields per table
    IF TG_OP = 'UPDATE' THEN
        changed_fields_array := ARRAY[]::TEXT[];
        
        -- Compare OLD and NEW records to find changed fields per table
        CASE TG_TABLE_NAME
            WHEN 'users' THEN
                IF OLD.name IS DISTINCT FROM NEW.name THEN
                    changed_fields_array := array_append(changed_fields_array, 'name');
                END IF;
                IF OLD.house_number IS DISTINCT FROM NEW.house_number THEN
                    changed_fields_array := array_append(changed_fields_array, 'house_number');
                END IF;
                IF OLD.role IS DISTINCT FROM NEW.role THEN
                    changed_fields_array := array_append(changed_fields_array, 'role');
                END IF;
                -- Handle optional fields safely
                IF COALESCE(OLD.phone_number, '') IS DISTINCT FROM COALESCE(NEW.phone_number, '') THEN
                    changed_fields_array := array_append(changed_fields_array, 'phone_number');
                END IF;
                IF COALESCE(OLD.position_id::TEXT, '') IS DISTINCT FROM COALESCE(NEW.position_id::TEXT, '') THEN
                    changed_fields_array := array_append(changed_fields_array, 'position_id');
                END IF;
            WHEN 'announcements' THEN
                IF OLD.title IS DISTINCT FROM NEW.title THEN
                    changed_fields_array := array_append(changed_fields_array, 'title');
                END IF;
                IF OLD.content IS DISTINCT FROM NEW.content THEN
                    changed_fields_array := array_append(changed_fields_array, 'content');
                END IF;
            WHEN 'financial_records' THEN
                IF OLD.type IS DISTINCT FROM NEW.type THEN
                    changed_fields_array := array_append(changed_fields_array, 'type');
                END IF;
                IF OLD.category IS DISTINCT FROM NEW.category THEN
                    changed_fields_array := array_append(changed_fields_array, 'category');
                END IF;
                IF OLD.amount IS DISTINCT FROM NEW.amount THEN
                    changed_fields_array := array_append(changed_fields_array, 'amount');
                END IF;
                IF COALESCE(OLD.description, '') IS DISTINCT FROM COALESCE(NEW.description, '') THEN
                    changed_fields_array := array_append(changed_fields_array, 'description');
                END IF;
                -- Handle status field if it exists
                IF OLD.status IS DISTINCT FROM NEW.status THEN
                    changed_fields_array := array_append(changed_fields_array, 'status');
                END IF;
            WHEN 'app_settings' THEN
                IF OLD.setting_value IS DISTINCT FROM NEW.setting_value THEN
                    changed_fields_array := array_append(changed_fields_array, 'setting_value');
                END IF;
                IF COALESCE(OLD.description, '') IS DISTINCT FROM COALESCE(NEW.description, '') THEN
                    changed_fields_array := array_append(changed_fields_array, 'description');
                END IF;
            WHEN 'albums' THEN
                IF OLD.title IS DISTINCT FROM NEW.title THEN
                    changed_fields_array := array_append(changed_fields_array, 'title');
                END IF;
                IF COALESCE(OLD.description, '') IS DISTINCT FROM COALESCE(NEW.description, '') THEN
                    changed_fields_array := array_append(changed_fields_array, 'description');
                END IF;
            WHEN 'positions' THEN
                IF OLD.position IS DISTINCT FROM NEW.position THEN
                    changed_fields_array := array_append(changed_fields_array, 'position');
                END IF;
                IF OLD."order" IS DISTINCT FROM NEW."order" THEN
                    changed_fields_array := array_append(changed_fields_array, 'order');
                END IF;
            ELSE
                -- Generic fallback for other tables
                IF OLD.* IS DISTINCT FROM NEW.* THEN
                    changed_fields_array := ARRAY['updated'];
                END IF;
        END CASE;
    END IF;
    
    -- Insert activity log using existing table structure with proper enum casting
    IF TG_OP = 'DELETE' THEN
        INSERT INTO activity_logs (
            table_name, 
            operation, 
            record_id, 
            old_data, 
            new_data,
            changed_fields,
            user_id, 
            user_info,
            ip_address, 
            user_agent,
            session_id,
            timestamp,
            description
        ) VALUES (
            TG_TABLE_NAME,
            operation_enum,  -- Use the properly cast enum
            record_id_value,
            to_jsonb(OLD),
            NULL,
            NULL,
            user_context.user_id,
            user_info_json,
            user_context.ip_address,
            user_context.user_agent,
            user_context.session_id,
            NOW(),
            'Record deleted from ' || TG_TABLE_NAME
        );
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO activity_logs (
            table_name, 
            operation, 
            record_id, 
            old_data, 
            new_data,
            changed_fields,
            user_id, 
            user_info,
            ip_address, 
            user_agent,
            session_id,
            timestamp,
            description
        ) VALUES (
            TG_TABLE_NAME,
            operation_enum,  -- Use the properly cast enum
            record_id_value,
            to_jsonb(OLD),
            to_jsonb(NEW),
            changed_fields_array,
            user_context.user_id,
            user_info_json,
            user_context.ip_address,
            user_context.user_agent,
            user_context.session_id,
            NOW(),
            'Record updated in ' || TG_TABLE_NAME || 
            CASE 
                WHEN array_length(changed_fields_array, 1) > 0 THEN 
                    ' (fields: ' || array_to_string(changed_fields_array, ', ') || ')'
                ELSE ''
            END
        );
        RETURN NEW;
    ELSIF TG_OP = 'INSERT' THEN
        INSERT INTO activity_logs (
            table_name, 
            operation, 
            record_id, 
            old_data, 
            new_data,
            changed_fields,
            user_id, 
            user_info,
            ip_address, 
            user_agent,
            session_id,
            timestamp,
            description
        ) VALUES (
            TG_TABLE_NAME,
            operation_enum,  -- Use the properly cast enum
            record_id_value,
            NULL,
            to_jsonb(NEW),
            NULL,
            user_context.user_id,
            user_info_json,
            user_context.ip_address,
            user_context.user_agent,
            user_context.session_id,
            NOW(),
            'New record created in ' || TG_TABLE_NAME
        );
        RETURN NEW;
    END IF;
    
    RETURN NULL;
END;
$$;

-- Recreate triggers for all main tables
CREATE TRIGGER users_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON users
    FOR EACH ROW EXECUTE FUNCTION log_activity();

CREATE TRIGGER announcements_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON announcements
    FOR EACH ROW EXECUTE FUNCTION log_activity();

CREATE TRIGGER albums_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON albums
    FOR EACH ROW EXECUTE FUNCTION log_activity();

CREATE TRIGGER financial_records_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON financial_records
    FOR EACH ROW EXECUTE FUNCTION log_activity();

CREATE TRIGGER payment_records_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON payment_records
    FOR EACH ROW EXECUTE FUNCTION log_activity();

CREATE TRIGGER positions_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON positions
    FOR EACH ROW EXECUTE FUNCTION log_activity();

CREATE TRIGGER app_settings_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON app_settings
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- Push subscriptions table (if exists)
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'push_subscriptions') THEN
        EXECUTE 'CREATE TRIGGER push_subscriptions_activity_log_trigger
            AFTER INSERT OR UPDATE OR DELETE ON push_subscriptions
            FOR EACH ROW EXECUTE FUNCTION log_activity()';
    END IF;
END $$;
