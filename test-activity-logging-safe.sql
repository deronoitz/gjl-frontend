-- Safe test script untuk memverifikasi activity logging system
-- Menggunakan data yang sudah ada, tidak membuat data baru

-- 1. Test get_current_user_context function
SELECT 'Testing get_current_user_context function...' as test_step;

-- Test tanpa context
SELECT 'No context set:' as test_case, * FROM get_current_user_context();

-- 2. Get existing data untuk test
SELECT 'Getting existing data for test...' as test_step;

-- Cek apakah ada users di database
SELECT 'Users count:' as info, COUNT(*) as count FROM users;

-- Cek apakah ada announcements di database  
SELECT 'Announcements count:' as info, COUNT(*) as count FROM announcements;

-- Get first user dan announcement untuk test
DO $$
DECLARE
    real_user_id UUID;
    test_announcement_id UUID;
    user_name TEXT;
    announcement_title TEXT;
BEGIN
    -- Get the first user from the database
    SELECT id, name INTO real_user_id, user_name FROM users LIMIT 1;
    
    IF real_user_id IS NULL THEN
        RAISE EXCEPTION 'No users found in database. Please create a user first.';
    END IF;
    
    -- Get first announcement
    SELECT id, title INTO test_announcement_id, announcement_title FROM announcements LIMIT 1;
    
    IF test_announcement_id IS NULL THEN
        RAISE NOTICE 'No announcements found. Will only test user context function.';
    ELSE
        RAISE NOTICE 'Will test with user: % (%) and announcement: % (%)', 
            user_name, real_user_id, announcement_title, test_announcement_id;
        
        -- Store for later use
        PERFORM set_config('test.user_id', real_user_id::TEXT, true);
        PERFORM set_config('test.announcement_id', test_announcement_id::TEXT, true);
        PERFORM set_config('test.original_title', announcement_title, true);
    END IF;
    
    -- Set context dengan user ID yang benar-benar ada
    PERFORM set_config('app.current_user_id', real_user_id::TEXT, true);
    PERFORM set_config('app.current_ip_address', '192.168.1.100', true);
    PERFORM set_config('app.current_user_agent', 'Mozilla/5.0 Test Browser', true);
    PERFORM set_config('app.current_session_id', gen_random_uuid()::TEXT, true);
    
    RAISE NOTICE 'Set user context for user ID: %', real_user_id;
END $$;

-- 3. Test context function dengan context yang sudah di-set
SELECT 'With context set:' as test_case, * FROM get_current_user_context();

-- 4. Test activity logging jika ada announcement
DO $$
DECLARE
    test_announcement_id UUID;
    original_title TEXT;
    test_title TEXT;
BEGIN
    -- Get stored values
    BEGIN
        test_announcement_id := current_setting('test.announcement_id', true)::UUID;
        original_title := current_setting('test.original_title', true);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'No announcement to test with. Skipping update test.';
        RETURN;
    END;
    
    IF test_announcement_id IS NOT NULL THEN
        -- Create unique test title
        test_title := original_title || ' [ACTIVITY LOG TEST ' || extract(epoch from now())::text || ']';
        
        RAISE NOTICE 'Testing activity logging with announcement ID: %', test_announcement_id;
        
        -- Update announcement untuk trigger activity log
        UPDATE announcements 
        SET title = test_title,
            updated_at = NOW()
        WHERE id = test_announcement_id;
        
        RAISE NOTICE 'Updated announcement title to: %', test_title;
        
        -- Wait a moment untuk memastikan log tercatat
        PERFORM pg_sleep(0.1);
        
        -- Restore original title
        UPDATE announcements 
        SET title = original_title,
            updated_at = NOW()
        WHERE id = test_announcement_id;
        
        RAISE NOTICE 'Restored original title: %', original_title;
    END IF;
END $$;

-- 5. Check activity logs
SELECT 'Checking recent activity logs...' as test_step;

SELECT 
    table_name,
    operation,
    record_id,
    user_id,
    CASE 
        WHEN user_info IS NOT NULL THEN 
            'user_info: ' || (user_info->>'name') || ' (' || (user_info->>'role') || ')'
        ELSE 'user_info: null'
    END as user_info_summary,
    ip_address,
    user_agent,
    session_id,
    changed_fields,
    description,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements'
  AND timestamp > NOW() - INTERVAL '2 minutes'
ORDER BY timestamp DESC
LIMIT 5;

-- 6. Detailed analysis
SELECT 'Activity logging analysis...' as test_step;

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No activity logs found in last 2 minutes'
        ELSE '✅ Found ' || COUNT(*) || ' activity log(s) in last 2 minutes'
    END as log_count_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '2 minutes';

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No activity logs with user_id found'
        WHEN COUNT(*) > 0 THEN '✅ Found ' || COUNT(*) || ' activity log(s) with user_id populated'
    END as user_id_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '2 minutes'
  AND user_id IS NOT NULL;

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No activity logs with user_info found'
        WHEN COUNT(*) > 0 THEN '✅ Found ' || COUNT(*) || ' activity log(s) with user_info populated'
    END as user_info_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '2 minutes'
  AND user_info IS NOT NULL;

-- 7. Clear context
SELECT set_config('app.current_user_id', '', true);
SELECT set_config('app.current_ip_address', '', true);
SELECT set_config('app.current_user_agent', '', true);
SELECT set_config('app.current_session_id', '', true);

-- Clear test settings
SELECT set_config('test.user_id', '', true);
SELECT set_config('test.announcement_id', '', true);
SELECT set_config('test.original_title', '', true);

SELECT '✅ Test completed successfully!' as result;
