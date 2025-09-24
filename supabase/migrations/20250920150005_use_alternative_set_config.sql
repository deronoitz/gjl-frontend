-- Alternative approach: Use different function name to avoid permission issues
-- Create new function with different name and update activity-logger to use it

-- Create app_set_config function as alternative to problematic set_config
CREATE OR REPLACE FUNCTION app_set_config(
    setting_name TEXT,
    new_value TEXT,
    is_local BOOLEAN DEFAULT TRUE
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Use PostgreSQL's built-in set_config function with explicit schema
    RETURN pg_catalog.set_config(setting_name, new_value, is_local);
END;
$$;

-- Grant execute permission to authenticated users and anon
GRANT EXECUTE ON FUNCTION app_set_config(TEXT, TEXT, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION app_set_config(TEXT, TEXT, BOOLEAN) TO anon;

-- Create app_get_config function for consistency
CREATE OR REPLACE FUNCTION app_get_config(
    setting_name TEXT,
    missing_ok BOOLEAN DEFAULT TRUE
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Use PostgreSQL's built-in current_setting function
    RETURN current_setting(setting_name, missing_ok);
END;
$$;

-- Grant execute permission
GRANT EXECUTE ON FUNCTION app_get_config(TEXT, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION app_get_config(TEXT, BOOLEAN) TO anon;

-- Update get_current_user_context to use new function names
CREATE OR REPLACE FUNCTION get_current_user_context()
RETURNS TABLE(user_id UUID, ip_address INET, user_agent TEXT, session_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Always try to get from application settings first (since we use custom auth)
    RETURN QUERY SELECT 
        COALESCE(
            -- Try app settings first using safe function
            NULLIF(app_get_config('app.current_user_id', true), '')::UUID,
            -- Fallback to auth.uid() if available
            auth.uid()
        ) as user_id,
        COALESCE(
            NULLIF(app_get_config('app.current_ip_address', true), '')::INET,
            NULL::INET
        ) as ip_address,
        COALESCE(
            NULLIF(app_get_config('app.current_user_agent', true), ''),
            NULL::TEXT
        ) as user_agent,
        COALESCE(
            NULLIF(app_get_config('app.current_session_id', true), '')::UUID,
            NULL::UUID
        ) as session_id;
END;
$$;

-- Test the new functions
DO $$
DECLARE
    test_result RECORD;
    test_user_id TEXT := 'f47ac10b-58cc-4372-a567-0e02b2c3d479';
BEGIN
    -- Test app_set_config function
    PERFORM app_set_config('app.test_setting', 'test_value_456', true);
    
    -- Test app_get_config function
    IF app_get_config('app.test_setting', true) = 'test_value_456' THEN
        RAISE NOTICE '✅ app_set_config and app_get_config are working correctly';
    ELSE
        RAISE EXCEPTION '❌ app_set_config or app_get_config is not working';
    END IF;
    
    -- Test user context functions
    PERFORM app_set_config('app.current_user_id', test_user_id, true);
    PERFORM app_set_config('app.current_ip_address', '192.168.1.123', true);
    PERFORM app_set_config('app.current_user_agent', 'Test Browser v2', true);
    PERFORM app_set_config('app.current_session_id', gen_random_uuid()::TEXT, true);
    
    -- Test get_current_user_context
    SELECT * INTO test_result FROM get_current_user_context();
    
    IF test_result.user_id IS NOT NULL THEN
        RAISE NOTICE '✅ get_current_user_context is working correctly with user_id: %', test_result.user_id;
    ELSE
        RAISE EXCEPTION '❌ get_current_user_context is not working';
    END IF;
    
    -- Clean up test settings
    PERFORM app_set_config('app.test_setting', '', true);
    PERFORM app_set_config('app.current_user_id', '', true);
    PERFORM app_set_config('app.current_ip_address', '', true);
    PERFORM app_set_config('app.current_user_agent', '', true);
    PERFORM app_set_config('app.current_session_id', '', true);
    
    RAISE NOTICE '🎉 All tests passed! Alternative functions are ready to use.';
END $$;
