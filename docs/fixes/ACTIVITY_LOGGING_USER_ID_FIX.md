# 🔧 Fix: Empty user_id in Activity Logs

## 🚨 Masalah
Setelah migrasi activity logging system, log tersimpan tetapi kolom `user_id` masih kosong ketika melakukan edit announcement.

## 🔍 Root Cause Analysis

1. **Route belum menggunakan `withUserContext`**: File `announcements/[id]/route.ts` belum dibungkus dengan user context
2. **Fungsi `get_current_user_context()` prioritas salah**: Mengutamakan `auth.uid()` padahal kita pakai custom auth
3. **Signature `withUserContext` tidak user-friendly**: Memerlukan parameter supabase yang redundant

## ✅ Solusi yang Diterapkan

### 1. Update Route Handler
File: `src/app/api/announcements/[id]/route.ts`

**Sebelum:**
```typescript
const { data: announcement, error } = await supabaseService
  .from('announcements')
  .update({...})
  .eq('id', resolvedParams.id)
  .single();
```

**Sesudah:**
```typescript
// Extract user context and wrap database operation
const userContext = extractUserContext(request, session.userId);

const { data: announcement, error } = await withUserContext(userContext, async () => {
  return await supabaseService
    .from('announcements')
    .update({...})
    .eq('id', resolvedParams.id)
    .single();
});
```

### 2. Fix Database Function
File: `supabase/migrations/20250920150003_fix_user_context_function.sql`

**Masalah:** Fungsi `get_current_user_context()` mengutamakan `auth.uid()` yang selalu null karena kita pakai custom auth.

**Solusi:** Prioritaskan application settings:
```sql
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
        -- ... other fields
    END;
$$;
```

### 3. Improve withUserContext Function
File: `src/lib/activity-logger.ts`

**Masalah:** Signature memerlukan parameter `supabase` yang redundant.

**Solusi:** Buat overload yang lebih mudah:
```typescript
// Overload 1: withUserContext(context, operation)
export async function withUserContext<T>(
  context: UserContext,
  operation: () => Promise<T>
): Promise<T>;

// Overload 2: withUserContext(supabase, context, operation)  
export async function withUserContext<T>(
  supabase: SupabaseClient,
  context: UserContext,
  operation: () => Promise<T>
): Promise<T>;
```

## 🚀 Langkah-langkah Implementasi

### 1. Jalankan Migrasi Baru
```bash
# Jalankan migrasi untuk fix user context function
supabase migration up --file 20250920150003_fix_user_context_function.sql

# Atau jalankan SQL langsung
psql -d your_database -f supabase/migrations/20250920150003_fix_user_context_function.sql
```

### 2. Deploy Kode Aplikasi
Pastikan perubahan pada file berikut sudah di-deploy:
- `src/app/api/announcements/[id]/route.ts`
- `src/lib/activity-logger.ts`

### 3. Test Activity Logging
```bash
# Jalankan test script
psql -d your_database -f test-activity-logging.sql
```

Atau test manual:
```sql
-- Set user context
SELECT set_config('app.current_user_id', 'your-user-uuid', true);
SELECT set_config('app.current_ip_address', '192.168.1.1', true);

-- Test update
UPDATE announcements SET title = 'Test Update' WHERE id = 'some-id';

-- Check logs
SELECT user_id, user_info, description FROM activity_logs 
WHERE table_name = 'announcements' 
ORDER BY timestamp DESC LIMIT 1;
```

## 🔍 Verifikasi

### 1. Cek User Context Function
```sql
-- Test tanpa context
SELECT * FROM get_current_user_context();

-- Test dengan context
SELECT set_config('app.current_user_id', 'f47ac10b-58cc-4372-a567-0e02b2c3d479', true);
SELECT * FROM get_current_user_context();
```

### 2. Test via API
```bash
# Edit announcement via API
curl -X PUT "http://localhost:3000/api/announcements/YOUR_ANNOUNCEMENT_ID" \
  -H "Content-Type: application/json" \
  -H "Cookie: session_token=YOUR_SESSION_TOKEN" \
  -d '{"title": "Updated Title", "content": "Updated content"}'

# Check activity logs
curl "http://localhost:3000/api/activity-logs" \
  -H "Cookie: session_token=YOUR_SESSION_TOKEN"
```

### 3. Expected Result
Activity log harus berisi:
```json
{
  "table_name": "announcements",
  "operation": "UPDATE",
  "user_id": "actual-user-uuid-not-null",
  "user_info": {
    "user_id": "actual-user-uuid",
    "name": "User Name",
    "house_number": "A123",
    "role": "admin"
  },
  "ip_address": "192.168.1.1",
  "user_agent": "Mozilla/5.0...",
  "changed_fields": ["title", "content"],
  "description": "Record updated in announcements (fields: title, content)"
}
```

## 🚨 Troubleshooting

### User ID masih null?
1. **Cek route handler**: Pastikan menggunakan `withUserContext`
2. **Cek session**: Pastikan `session.userId` tidak null
3. **Cek database function**: Test `get_current_user_context()` manual
4. **Cek logs**: Lihat error di console aplikasi

### Context tidak ter-set?
```sql
-- Debug current settings
SELECT 
  current_setting('app.current_user_id', true) as user_id,
  current_setting('app.current_ip_address', true) as ip_address;
```

### Trigger tidak jalan?
```sql
-- Cek trigger exists
SELECT * FROM information_schema.triggers 
WHERE trigger_name LIKE '%activity_log%';

-- Test trigger manual
UPDATE announcements SET title = title WHERE id = 'some-id';
```

## 📋 Checklist

- [ ] Migrasi `20250920150003_fix_user_context_function.sql` berhasil
- [ ] Route handler menggunakan `withUserContext`
- [ ] Function `get_current_user_context()` return user_id yang benar
- [ ] Activity logs berisi user_id yang valid
- [ ] User info ter-populate dengan benar
- [ ] IP address dan user agent tercatat

## 🎯 Files yang Diubah

1. `supabase/migrations/20250920150003_fix_user_context_function.sql` - Fix database function
2. `src/app/api/announcements/[id]/route.ts` - Add user context wrapper
3. `src/lib/activity-logger.ts` - Improve withUserContext signature
4. `supabase/MIGRATION_ORDER.md` - Update migration order
5. `test-activity-logging.sql` - Test script untuk verifikasi

---

**✅ Status**: Implementasi selesai, siap untuk testing dan deployment.
