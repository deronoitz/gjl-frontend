-- Test script untuk memverifikasi alternative functions (app_set_config & app_get_config)
-- Gunakan ini jika ada permission error dengan set_config

-- 1. Test alternative functions
SELECT '🧪 Testing alternative functions (app_set_config & app_get_config)...' as test_step;

-- Test basic functionality
SELECT app_set_config('app.test_setting', 'alternative_test_value', true) as app_set_config_result;

-- Verify setting was set
SELECT 
    'app.test_setting' as setting_name,
    app_get_config('app.test_setting', true) as current_value,
    CASE 
        WHEN app_get_config('app.test_setting', true) = 'alternative_test_value' 
        THEN '✅ PASS' 
        ELSE '❌ FAIL' 
    END as test_result;

-- 2. Test user context setting with alternative functions
SELECT '🧪 Testing user context with alternative functions...' as test_step;

DO $$
DECLARE
    real_user_id UUID;
    user_name TEXT;
    test_ip TEXT := '192.168.1.250';
    test_agent TEXT := 'Alternative Functions Test Browser';
    test_session UUID := gen_random_uuid();
BEGIN
    -- Get real user
    SELECT id, name INTO real_user_id, user_name FROM users LIMIT 1;
    
    IF real_user_id IS NULL THEN
        RAISE EXCEPTION 'No users found in database';
    END IF;
    
    RAISE NOTICE '🔧 Using real user: % (%)', user_name, real_user_id;
    
    -- Set user context using alternative functions
    PERFORM app_set_config('app.current_user_id', real_user_id::TEXT, true);
    PERFORM app_set_config('app.current_ip_address', test_ip, true);
    PERFORM app_set_config('app.current_user_agent', test_agent, true);
    PERFORM app_set_config('app.current_session_id', test_session::TEXT, true);
    
    RAISE NOTICE '✅ User context set with alternative functions';
END $$;

-- 3. Verify user context with updated get_current_user_context
SELECT '🔍 Verifying user context with updated function...' as test_step;

SELECT 
    user_id,
    ip_address,
    user_agent,
    session_id,
    CASE 
        WHEN user_id IS NOT NULL THEN '✅ user_id OK'
        ELSE '❌ user_id NULL'
    END as user_id_status,
    CASE 
        WHEN ip_address IS NOT NULL THEN '✅ ip_address OK'
        ELSE '❌ ip_address NULL'
    END as ip_status,
    CASE 
        WHEN user_agent IS NOT NULL THEN '✅ user_agent OK'
        ELSE '❌ user_agent NULL'
    END as agent_status
FROM get_current_user_context();

-- 4. Test activity logging dengan alternative functions
SELECT '🧪 Testing activity logging with alternative functions...' as test_step;

DO $$
DECLARE
    test_announcement_id UUID;
    original_title TEXT;
    test_title TEXT;
    log_count_before INT;
    log_count_after INT;
    latest_log RECORD;
BEGIN
    -- Get first announcement
    SELECT id, title INTO test_announcement_id, original_title FROM announcements LIMIT 1;
    
    IF test_announcement_id IS NULL THEN
        RAISE NOTICE '⚠️ No announcements found for testing';
        RETURN;
    END IF;
    
    -- Count logs before
    SELECT COUNT(*) INTO log_count_before 
    FROM activity_logs 
    WHERE table_name = 'announcements' 
      AND timestamp > NOW() - INTERVAL '1 minute';
    
    RAISE NOTICE '📊 Activity logs before test: %', log_count_before;
    
    -- Create unique test title
    test_title := original_title || ' [ALT FUNCTIONS TEST ' || extract(epoch from now())::text || ']';
    
    -- Update untuk trigger activity log
    UPDATE announcements 
    SET title = test_title,
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE '📝 Updated announcement: %', test_title;
    
    -- Small delay
    PERFORM pg_sleep(0.2);
    
    -- Count logs after
    SELECT COUNT(*) INTO log_count_after 
    FROM activity_logs 
    WHERE table_name = 'announcements' 
      AND timestamp > NOW() - INTERVAL '1 minute';
    
    RAISE NOTICE '📊 Activity logs after test: %', log_count_after;
    
    -- Get latest log
    SELECT * INTO latest_log
    FROM activity_logs 
    WHERE table_name = 'announcements'
      AND timestamp > NOW() - INTERVAL '1 minute'
    ORDER BY timestamp DESC 
    LIMIT 1;
    
    -- Analyze latest log
    IF latest_log.user_id IS NOT NULL THEN
        RAISE NOTICE '✅ Latest log has user_id: %', latest_log.user_id;
    ELSE
        RAISE NOTICE '❌ Latest log has NULL user_id';
    END IF;
    
    IF latest_log.user_info IS NOT NULL THEN
        RAISE NOTICE '✅ Latest log has user_info: %', latest_log.user_info->>'name';
    ELSE
        RAISE NOTICE '❌ Latest log has NULL user_info';
    END IF;
    
    -- Restore original title
    UPDATE announcements 
    SET title = original_title,
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE '🔄 Restored original title: %', original_title;
    
    -- Report result
    IF log_count_after > log_count_before AND latest_log.user_id IS NOT NULL THEN
        RAISE NOTICE '🎉 SUCCESS: Activity logging is working with user_id populated!';
    ELSIF log_count_after > log_count_before THEN
        RAISE NOTICE '⚠️ PARTIAL: Activity logging works but user_id is still null';
    ELSE
        RAISE NOTICE '❌ FAILED: Activity logging may not be working';
    END IF;
END $$;

-- 5. Detailed analysis of recent logs
SELECT '📋 Detailed analysis of recent activity logs...' as test_step;

SELECT 
    'Recent Log #' || ROW_NUMBER() OVER (ORDER BY timestamp DESC) as log_number,
    table_name,
    operation,
    CASE 
        WHEN user_id IS NOT NULL THEN '✅ ' || user_id::TEXT
        ELSE '❌ NULL'
    END as user_id_status,
    CASE 
        WHEN user_info IS NOT NULL THEN '✅ ' || (user_info->>'name') || ' (' || (user_info->>'role') || ')'
        ELSE '❌ NULL'
    END as user_info_status,
    CASE 
        WHEN ip_address IS NOT NULL THEN '✅ ' || ip_address::TEXT
        ELSE '❌ NULL'
    END as ip_address_status,
    CASE 
        WHEN user_agent IS NOT NULL THEN '✅ Present'
        ELSE '❌ NULL'
    END as user_agent_status,
    changed_fields,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements'
  AND timestamp > NOW() - INTERVAL '3 minutes'
ORDER BY timestamp DESC
LIMIT 5;

-- 6. Final summary
SELECT '📊 Final Test Summary...' as test_step;

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No recent activity logs found'
        ELSE '✅ Found ' || COUNT(*) || ' recent activity log(s)'
    END as log_count_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '3 minutes';

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No logs with user_id found'
        ELSE '🎉 SUCCESS: Found ' || COUNT(*) || ' log(s) with user_id populated!'
    END as user_id_populated_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '3 minutes'
  AND user_id IS NOT NULL;

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No logs with user_info found'
        ELSE '🎉 SUCCESS: Found ' || COUNT(*) || ' log(s) with user_info populated!'
    END as user_info_populated_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '3 minutes'
  AND user_info IS NOT NULL
  AND user_info->>'name' != 'System';

-- Clean up
SELECT app_set_config('app.current_user_id', '', true);
SELECT app_set_config('app.current_ip_address', '', true);
SELECT app_set_config('app.current_user_agent', '', true);
SELECT app_set_config('app.current_session_id', '', true);
SELECT app_set_config('app.test_setting', '', true);

SELECT '🎉 Alternative functions test completed! Check results above.' as final_result;
