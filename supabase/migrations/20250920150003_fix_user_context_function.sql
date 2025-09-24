-- Fix get_current_user_context function to prioritize application-set context
-- Since we use custom auth, not Supabase Auth, we should prioritize app settings

CREATE OR REPLACE FUNCTION get_current_user_context()
RETURNS TABLE(user_id UUID, ip_address INET, user_agent TEXT, session_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Always try to get from application settings first (since we use custom auth)
    RETURN QUERY SELECT 
        COALESCE(
            -- Try app settings first
            NULLIF(current_setting('app.current_user_id', true), '')::UUID,
            -- Fallback to auth.uid() if available
            auth.uid()
        ) as user_id,
        COALESCE(
            NULLIF(current_setting('app.current_ip_address', true), '')::INET,
            NULL::INET
        ) as ip_address,
        COALESCE(
            NULLIF(current_setting('app.current_user_agent', true), ''),
            NULL::TEXT
        ) as user_agent,
        COALESCE(
            NULLIF(current_setting('app.current_session_id', true), '')::UUID,
            NULL::UUID
        ) as session_id;
END;
$$;

-- Test the function to make sure it works
DO $$
DECLARE
    test_result RECORD;
BEGIN
    -- Test with no context set
    SELECT * INTO test_result FROM get_current_user_context();
    RAISE NOTICE 'Test 1 - No context: user_id=%, ip_address=%, user_agent=%, session_id=%', 
        test_result.user_id, test_result.ip_address, test_result.user_agent, test_result.session_id;
    
    -- Test with context set
    PERFORM set_config('app.current_user_id', 'f47ac10b-58cc-4372-a567-0e02b2c3d479', true);
    PERFORM set_config('app.current_ip_address', '192.168.1.1', true);
    PERFORM set_config('app.current_user_agent', 'Test Agent', true);
    PERFORM set_config('app.current_session_id', 'f47ac10b-58cc-4372-a567-0e02b2c3d480', true);
    
    SELECT * INTO test_result FROM get_current_user_context();
    RAISE NOTICE 'Test 2 - With context: user_id=%, ip_address=%, user_agent=%, session_id=%', 
        test_result.user_id, test_result.ip_address, test_result.user_agent, test_result.session_id;
        
    -- Clean up test settings
    PERFORM set_config('app.current_user_id', '', true);
    PERFORM set_config('app.current_ip_address', '', true);
    PERFORM set_config('app.current_user_agent', '', true);
    PERFORM set_config('app.current_session_id', '', true);
END $$;
