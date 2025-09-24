-- Test script untuk memverifikasi activity logging system
-- Jalankan setelah migrasi 20250920150003_fix_user_context_function.sql

-- 1. Test get_current_user_context function
SELECT 'Testing get_current_user_context function...' as test_step;

-- Test tanpa context
SELECT 'No context set:' as test_case, * FROM get_current_user_context();

-- Get a real user ID from the database
DO $$
DECLARE
    real_user_id UUID;
BEGIN
    -- Get the first user from the database
    SELECT id INTO real_user_id FROM users LIMIT 1;
    
    IF real_user_id IS NULL THEN
        RAISE EXCEPTION 'No users found in database. Please create a user first.';
    END IF;
    
    -- Set context dengan user ID yang benar-benar ada
    PERFORM set_config('app.current_user_id', real_user_id::TEXT, true);
    PERFORM set_config('app.current_ip_address', '192.168.1.100', true);
    PERFORM set_config('app.current_user_agent', 'Mozilla/5.0 Test Browser', true);
    PERFORM set_config('app.current_session_id', gen_random_uuid()::TEXT, true);
    
    RAISE NOTICE 'Using real user ID: %', real_user_id;
END $$;

SELECT 'With context set:' as test_case, * FROM get_current_user_context();

-- 2. Test activity logging dengan context
SELECT 'Testing activity logging with context...' as test_step;

-- Insert test announcement using real user ID
DO $$
DECLARE
    real_user_id UUID;
    test_announcement_id UUID;
BEGIN
    -- Get the same user ID we used for context
    SELECT current_setting('app.current_user_id', true)::UUID INTO real_user_id;
    
    -- Generate test announcement ID
    test_announcement_id := gen_random_uuid();
    
    -- Store for cleanup later
    PERFORM set_config('test.announcement_id', test_announcement_id::TEXT, true);
    
    INSERT INTO announcements (id, title, content, author_id, created_at, updated_at)
    VALUES (
        test_announcement_id,
        'Test Announcement for Activity Logging',
        'This is a test announcement to verify activity logging works correctly.',
        real_user_id,
        NOW(),
        NOW()
    );
    
    RAISE NOTICE 'Created test announcement with ID: %', test_announcement_id;
END $$;

-- Update test announcement
DO $$
DECLARE
    test_announcement_id UUID;
BEGIN
    -- Get the test announcement ID
    SELECT current_setting('test.announcement_id', true)::UUID INTO test_announcement_id;
    
    UPDATE announcements 
    SET title = 'Updated Test Announcement', 
        content = 'This announcement has been updated to test activity logging.',
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE 'Updated test announcement with ID: %', test_announcement_id;
END $$;

-- 3. Check activity logs
SELECT 'Checking activity logs...' as test_step;

SELECT 
    table_name,
    operation,
    record_id,
    user_id,
    user_info,
    ip_address,
    user_agent,
    session_id,
    changed_fields,
    description,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements'
  AND timestamp > NOW() - INTERVAL '5 minutes'
ORDER BY timestamp DESC;

-- 4. Clean up test data
DO $$
DECLARE
    test_announcement_id UUID;
BEGIN
    -- Get the test announcement ID
    SELECT current_setting('test.announcement_id', true)::UUID INTO test_announcement_id;
    
    DELETE FROM announcements WHERE id = test_announcement_id;
    
    RAISE NOTICE 'Deleted test announcement with ID: %', test_announcement_id;
END $$;

-- Clear context
SELECT set_config('app.current_user_id', '', true);
SELECT set_config('app.current_ip_address', '', true);
SELECT set_config('app.current_user_agent', '', true);
SELECT set_config('app.current_session_id', '', true);

SELECT 'Test completed!' as result;
