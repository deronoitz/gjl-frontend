# 🚀 Panduan Migrasi Database Supabase

Panduan lengkap untuk melakukan migrasi database Supabase menggunakan CLI dan mengatasi masalah activity logging system.

## 📋 Prerequisites

1. **Supabase CLI** terinstall
2. **Docker** berjalan (untuk local development)
3. **Project ID** Supabase yang valid
4. **Database credentials** untuk production

## 🔧 Setup Environment

### 1. Cek Status Supabase
```bash
# Cek status project lokal
supabase status

# Jika Docker belum berjalan
# macOS dengan Colima:
colima start

# atau Docker Desktop:
# Buka Docker Desktop aplikasi
```

### 2. Login ke Supabase
```bash
# Login dengan access token
supabase login

# Atau set environment variable
export SUPABASE_ACCESS_TOKEN="your-access-token"
```

## 📁 File Migrasi yang Perlu Dijalankan

Berdasarkan error yang terjadi, kita perlu menjalankan migrasi dalam urutan berikut:

### Migrasi Activity Logging (Prioritas Tinggi)
```bash
# 1. Update activity logs system
supabase migration up --file 20250920150000_update_activity_logs_system.sql

# 2. Fix trigger function untuk berbagai struktur tabel
supabase migration up --file 20250920150001_fix_activity_logs_trigger.sql

# 3. Fix operation_type enum casting (TERBARU - mengatasi error)
supabase migration up --file 20250920150002_fix_operation_type_casting.sql
```

## 🎯 Mengatasi Error Operation Type

Error yang terjadi:
```
column "operation" is of type operation_type but expression is of type text
```

### Solusi yang Sudah Dibuat
File `20250920150002_fix_operation_type_casting.sql` mengatasi masalah ini dengan:

1. **Memastikan enum `operation_type` ada**:
   ```sql
   CREATE TYPE operation_type AS ENUM ('INSERT', 'UPDATE', 'DELETE');
   ```

2. **Proper type casting dalam trigger**:
   ```sql
   CASE TG_OP
       WHEN 'INSERT' THEN operation_enum := 'INSERT'::operation_type;
       WHEN 'UPDATE' THEN operation_enum := 'UPDATE'::operation_type;
       WHEN 'DELETE' THEN operation_enum := 'DELETE'::operation_type;
   END CASE;
   ```

## 🚀 Langkah-langkah Migrasi

### Opsi 1: Migrasi Lokal (Development)

```bash
# 1. Start Supabase lokal
supabase start

# 2. Jalankan migrasi yang belum dijalankan
supabase migration up

# 3. Atau jalankan migrasi spesifik
supabase migration up --file 20250920150002_fix_operation_type_casting.sql

# 4. Cek status migrasi
supabase migration list
```

### Opsi 2: Migrasi ke Production

```bash
# 1. Link ke project production
supabase link --project-ref YOUR_PROJECT_REF

# 2. Cek migrasi yang belum dijalankan
supabase db diff

# 3. Push migrasi ke production
supabase db push

# Atau jalankan migrasi spesifik
supabase migration up --file 20250920150002_fix_operation_type_casting.sql --db-url "your-production-db-url"
```

### Opsi 3: Manual SQL Execution

Jika CLI tidak tersedia, jalankan SQL langsung:

```sql
-- 1. Pastikan enum operation_type ada
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'operation_type') THEN
        CREATE TYPE operation_type AS ENUM ('INSERT', 'UPDATE', 'DELETE');
    END IF;
END $$;

-- 2. Jalankan isi file 20250920150002_fix_operation_type_casting.sql
-- (Copy-paste seluruh isi file ke SQL editor)
```

## 🔍 Verifikasi Migrasi

### 1. Cek Tabel Activity Logs
```sql
-- Cek struktur tabel
\d activity_logs

-- Cek enum operation_type
SELECT enumlabel FROM pg_enum WHERE enumtypid = 'operation_type'::regtype;
```

### 2. Test Activity Logging
```sql
-- Test insert ke announcements
INSERT INTO announcements (title, content, created_by) 
VALUES ('Test Announcement', 'Test content', 'user-uuid');

-- Cek apakah log tercatat
SELECT 
    table_name,
    operation,
    user_id,
    description,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements'
ORDER BY timestamp DESC 
LIMIT 5;
```

### 3. Test Update Operation
```sql
-- Test update announcement
UPDATE announcements 
SET title = 'Updated Title' 
WHERE id = 'announcement-id';

-- Cek log update
SELECT 
    table_name,
    operation,
    changed_fields,
    old_data->>'title' as old_title,
    new_data->>'title' as new_title,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND operation = 'UPDATE'
ORDER BY timestamp DESC 
LIMIT 1;
```

## 🛠️ Troubleshooting

### Error: Docker tidak berjalan
```bash
# macOS dengan Colima
colima start

# Atau gunakan Docker Desktop
open -a Docker
```

### Error: Permission denied
```bash
# Set proper permissions
chmod +x supabase/migrations/*.sql

# Atau jalankan dengan sudo (tidak disarankan)
sudo supabase migration up
```

### Error: Migration already applied
```bash
# Cek status migrasi
supabase migration list

# Force re-run migrasi (hati-hati!)
supabase migration up --force
```

### Error: Connection refused
```bash
# Cek koneksi database
supabase status

# Reset database lokal
supabase db reset

# Atau restart services
supabase stop
supabase start
```

## 📊 Monitoring Migrasi

### Cek Log Migrasi
```bash
# Lihat log Supabase
supabase logs

# Lihat log database
supabase logs db
```

### Cek Performance
```sql
-- Cek jumlah activity logs
SELECT COUNT(*) FROM activity_logs;

-- Cek activity logs per tabel
SELECT 
    table_name, 
    COUNT(*) as log_count,
    MAX(timestamp) as last_activity
FROM activity_logs 
GROUP BY table_name
ORDER BY log_count DESC;
```

## 🎉 Setelah Migrasi Berhasil

1. **Test semua fitur** yang menggunakan activity logging
2. **Monitor performance** database
3. **Backup database** production
4. **Update dokumentasi** API jika diperlukan

## 📞 Bantuan Lebih Lanjut

Jika masih ada masalah:

1. Cek [Supabase Documentation](https://supabase.com/docs)
2. Lihat log error detail dengan `supabase logs`
3. Gunakan `supabase db diff` untuk melihat perbedaan schema
4. Konsultasi dengan tim development

---

**⚠️ Penting**: Selalu backup database production sebelum menjalankan migrasi!
