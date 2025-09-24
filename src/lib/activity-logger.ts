import { SupabaseClient } from '@supabase/supabase-js';
import { NextRequest } from 'next/server';

export interface UserContext {
  userId: string;
  ipAddress?: string;
  userAgent?: string;
  sessionId?: string;
}

/**
 * Sets user context for activity logging in Supabase
 * This context will be used by database triggers to populate user_id in activity_logs
 */
export async function setUserContext(
  supabase: SupabaseClient,
  context: UserContext
): Promise<void> {
  try {
    // Set user context in Supabase session using alternative function
    await supabase.rpc('app_set_config', {
      setting_name: 'app.current_user_id',
      new_value: context.userId,
      is_local: true
    });

    if (context.ipAddress) {
      await supabase.rpc('app_set_config', {
        setting_name: 'app.current_ip_address', 
        new_value: context.ipAddress,
        is_local: true
      });
    }

    if (context.userAgent) {
      await supabase.rpc('app_set_config', {
        setting_name: 'app.current_user_agent',
        new_value: context.userAgent,
        is_local: true
      });
    }

    if (context.sessionId) {
      await supabase.rpc('app_set_config', {
        setting_name: 'app.current_session_id',
        new_value: context.sessionId,
        is_local: true
      });
    }
  } catch (error) {
    console.error('Failed to set user context for activity logging:', error);
    // Don't throw error - activity logging is not critical for main functionality
  }
}

/**
 * Clears user context after database operations
 */
export async function clearUserContext(supabase: SupabaseClient): Promise<void> {
  try {
    await supabase.rpc('app_set_config', {
      setting_name: 'app.current_user_id',
      new_value: '',
      is_local: true
    });

    await supabase.rpc('app_set_config', {
      setting_name: 'app.current_ip_address',
      new_value: '',
      is_local: true
    });

    await supabase.rpc('app_set_config', {
      setting_name: 'app.current_user_agent', 
      new_value: '',
      is_local: true
    });

    await supabase.rpc('app_set_config', {
      setting_name: 'app.current_session_id',
      new_value: '',
      is_local: true
    });
  } catch (error) {
    console.error('Failed to clear user context:', error);
  }
}

/**
 * Extracts user context from NextRequest
 */
export function extractUserContext(request: NextRequest, userId: string, sessionId?: string): UserContext {
  // Get client IP address
  const forwarded = request.headers.get('x-forwarded-for');
  const realIp = request.headers.get('x-real-ip');
  const remoteAddr = request.headers.get('x-vercel-forwarded-for') || 
                    request.headers.get('x-forwarded-for') ||
                    request.headers.get('remote-addr');
  
  const ipAddress = forwarded?.split(',')[0] || realIp || remoteAddr || undefined;
  
  // Get user agent
  const userAgent = request.headers.get('user-agent') || undefined;

  return {
    userId,
    ipAddress,
    userAgent,
    sessionId
  };
}

/**
 * Wrapper function to execute database operations with user context
 */
export async function withUserContext<T>(
  context: UserContext,
  operation: () => Promise<T>
): Promise<T>;
export async function withUserContext<T>(
  supabase: SupabaseClient,
  context: UserContext,
  operation: () => Promise<T>
): Promise<T>;
export async function withUserContext<T>(
  contextOrSupabase: UserContext | SupabaseClient,
  contextOrOperation: UserContext | (() => Promise<T>),
  operation?: () => Promise<T>
): Promise<T> {
  let supabase: SupabaseClient;
  let context: UserContext;
  let op: () => Promise<T>;

  // Handle overloads
  if (operation) {
    // Three parameter version: withUserContext(supabase, context, operation)
    supabase = contextOrSupabase as SupabaseClient;
    context = contextOrOperation as UserContext;
    op = operation;
  } else {
    // Two parameter version: withUserContext(context, operation)
    // Use supabaseService as default
    const { supabaseService } = await import('@/lib/supabase');
    supabase = supabaseService;
    context = contextOrSupabase as UserContext;
    op = contextOrOperation as () => Promise<T>;
  }

  try {
    // Set user context
    await setUserContext(supabase, context);
    
    // Execute operation
    const result = await op();
    
    return result;
  } finally {
    // Always clear context after operation
    await clearUserContext(supabase);
  }
}

/**
 * Manual activity logging function for cases where triggers don't capture everything
 */
export async function logActivity(
  supabase: SupabaseClient,
  params: {
    tableName: string;
    operation: 'INSERT' | 'UPDATE' | 'DELETE';
    recordId: string;
    oldData?: Record<string, any>;
    newData?: Record<string, any>;
    changedFields?: string[];
    userId: string;
    userInfo?: Record<string, any>;
    ipAddress?: string;
    userAgent?: string;
    sessionId?: string;
    description?: string;
  }
): Promise<void> {
  try {
    await supabase.from('activity_logs').insert({
      table_name: params.tableName,
      operation: params.operation,
      record_id: params.recordId,
      old_data: params.oldData || null,
      new_data: params.newData || null,
      changed_fields: params.changedFields || null,
      user_id: params.userId,
      user_info: params.userInfo || null,
      ip_address: params.ipAddress || null,
      user_agent: params.userAgent || null,
      session_id: params.sessionId || null,
      timestamp: new Date().toISOString(),
      description: params.description || `${params.operation} operation on ${params.tableName}`
    });
  } catch (error) {
    console.error('Failed to log activity manually:', error);
    // Don't throw - logging failure shouldn't break main functionality
  }
}
