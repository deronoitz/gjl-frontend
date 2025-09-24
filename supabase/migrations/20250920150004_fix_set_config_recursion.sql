-- Fix set_config function infinite recursion issue
-- The function was calling itself instead of PostgreSQL's built-in set_config
-- We can't drop the function due to permissions, so we'll just recreate it with proper implementation

-- Create a properly named wrapper function to avoid conflicts
CREATE OR REPLACE FUNCTION set_app_config(
    setting_name TEXT,
    new_value TEXT,
    is_local BOOLEAN DEFAULT TRUE
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Use PostgreSQL's built-in set_config function (note: no recursion)
    RETURN pg_catalog.set_config(setting_name, new_value, is_local);
END;
$$;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION set_app_config(TEXT, TEXT, BOOLEAN) TO authenticated;

-- Fix the original function with proper implementation (no DROP needed)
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
    -- Use PostgreSQL's built-in set_config function with explicit schema to avoid recursion
    RETURN pg_catalog.set_config(setting_name, new_value, is_local);
END;
$$;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION set_config(TEXT, TEXT, BOOLEAN) TO authenticated;

-- Test the fixed function
DO $$
BEGIN
    -- Test set_config function
    PERFORM set_config('test.setting', 'test_value', true);
    
    -- Verify it works
    IF current_setting('test.setting', true) = 'test_value' THEN
        RAISE NOTICE '✅ set_config function is working correctly';
    ELSE
        RAISE EXCEPTION '❌ set_config function is not working';
    END IF;
    
    -- Clean up test setting
    PERFORM set_config('test.setting', '', true);
END $$;
