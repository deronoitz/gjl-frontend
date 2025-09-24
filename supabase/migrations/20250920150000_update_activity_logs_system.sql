-- Update existing activity_logs system to support user context from application
-- The table already exists with proper structure, we just need to add functions and triggers

-- Create set_config function wrapper for activity logging if not exists
CREATE OR REPLACE FUNCTION set_config(
    setting_name TEXT,
    new_value TEXT,
    is_local BOOLEAN DEFAULT TRUE
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Use PostgreSQL's built-in set_config function
    RETURN set_config(setting_name, new_value, is_local);
END;
$$;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION set_config(TEXT, TEXT, BOOLEAN) TO authenticated;

-- Create function to get current user context
CREATE OR REPLACE FUNCTION get_current_user_context()
RETURNS TABLE(user_id UUID, ip_address INET, user_agent TEXT, session_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Try to get user from auth context first
    IF auth.uid() IS NOT NULL THEN
        RETURN QUERY SELECT 
            auth.uid(),
            NULL::INET,
            NULL::TEXT,
            NULL::UUID;
    ELSE
        -- If no auth context, try to get from current setting (set by application)
        RETURN QUERY SELECT 
            COALESCE(current_setting('app.current_user_id', true)::UUID, NULL),
            COALESCE(current_setting('app.current_ip_address', true)::INET, NULL),
            COALESCE(current_setting('app.current_user_agent', true), NULL),
            COALESCE(current_setting('app.current_session_id', true)::UUID, NULL);
    END IF;
END;
$$;

-- Enhanced trigger function for activity logging that works with existing table structure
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
    operation_type TEXT;
BEGIN
    -- Get user context
    SELECT * INTO user_context FROM get_current_user_context();
    
    -- Determine record ID based on table structure and operation
    IF TG_OP = 'DELETE' THEN
        operation_type := 'DELETE';
        -- For DELETE, use OLD record - handle different table structures
        CASE TG_TABLE_NAME
            WHEN 'users' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'announcements' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'financial_records' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'payment_records' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'albums' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'app_settings' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'positions' THEN
                record_id_value := OLD.id::TEXT;
            WHEN 'push_subscriptions' THEN
                record_id_value := OLD.id::TEXT;
            ELSE
                -- Fallback for unknown tables
                record_id_value := COALESCE(OLD.id::TEXT, 'unknown');
        END CASE;
    ELSE
        operation_type := TG_OP;
        -- For INSERT/UPDATE, use NEW record - handle different table structures
        CASE TG_TABLE_NAME
            WHEN 'users' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'announcements' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'financial_records' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'payment_records' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'albums' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'app_settings' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'positions' THEN
                record_id_value := NEW.id::TEXT;
            WHEN 'push_subscriptions' THEN
                record_id_value := NEW.id::TEXT;
            ELSE
                -- Fallback for unknown tables
                record_id_value := COALESCE(NEW.id::TEXT, 'unknown');
        END CASE;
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
    
    -- For UPDATE operations, determine changed fields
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
                IF OLD.phone_number IS DISTINCT FROM NEW.phone_number THEN
                    changed_fields_array := array_append(changed_fields_array, 'phone_number');
                END IF;
                IF OLD.position_id IS DISTINCT FROM NEW.position_id THEN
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
                IF OLD.description IS DISTINCT FROM NEW.description THEN
                    changed_fields_array := array_append(changed_fields_array, 'description');
                END IF;
                IF OLD.status IS DISTINCT FROM NEW.status THEN
                    changed_fields_array := array_append(changed_fields_array, 'status');
                END IF;
            WHEN 'app_settings' THEN
                IF OLD.setting_value IS DISTINCT FROM NEW.setting_value THEN
                    changed_fields_array := array_append(changed_fields_array, 'setting_value');
                END IF;
                IF OLD.description IS DISTINCT FROM NEW.description THEN
                    changed_fields_array := array_append(changed_fields_array, 'description');
                END IF;
            ELSE
                -- Generic fallback for other tables
                IF OLD.* IS DISTINCT FROM NEW.* THEN
                    changed_fields_array := ARRAY['updated'];
                END IF;
        END CASE;
    END IF;
    
    -- Insert activity log using existing table structure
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
            operation_type,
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
            operation_type,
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
            'Record updated in ' || TG_TABLE_NAME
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
            operation_type,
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

-- Drop existing triggers if they exist (to avoid conflicts)
DROP TRIGGER IF EXISTS users_activity_log_trigger ON users;
DROP TRIGGER IF EXISTS announcements_activity_log_trigger ON announcements;
DROP TRIGGER IF EXISTS albums_activity_log_trigger ON albums;
DROP TRIGGER IF EXISTS financial_records_activity_log_trigger ON financial_records;
DROP TRIGGER IF EXISTS payment_records_activity_log_trigger ON payment_records;
DROP TRIGGER IF EXISTS positions_activity_log_trigger ON positions;
DROP TRIGGER IF EXISTS app_settings_activity_log_trigger ON app_settings;
DROP TRIGGER IF EXISTS push_subscriptions_activity_log_trigger ON push_subscriptions;

-- Create triggers for all main tables
-- Users table
CREATE TRIGGER users_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON users
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- Announcements table  
CREATE TRIGGER announcements_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON announcements
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- Albums table
CREATE TRIGGER albums_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON albums
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- Financial records table
CREATE TRIGGER financial_records_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON financial_records
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- Payment records table
CREATE TRIGGER payment_records_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON payment_records
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- Positions table
CREATE TRIGGER positions_activity_log_trigger
    AFTER INSERT OR UPDATE OR DELETE ON positions
    FOR EACH ROW EXECUTE FUNCTION log_activity();

-- App settings table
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
