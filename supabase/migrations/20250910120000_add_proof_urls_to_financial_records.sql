-- Add proof_urls column to financial_records table for multiple file uploads
-- This allows storing multiple proof URLs as a JSON array while keeping backward compatibility

-- Add proof_urls column to store array of URLs
ALTER TABLE financial_records 
ADD COLUMN proof_urls JSONB;

-- Create index for proof_urls column for better performance
CREATE INDEX idx_financial_records_proof_urls ON financial_records USING GIN (proof_urls);

-- Add comment to describe the column
COMMENT ON COLUMN financial_records.proof_urls IS 'Array of proof URLs for multiple file uploads (JSON array of strings)';
COMMENT ON COLUMN financial_records.proof_url IS 'Single proof URL - kept for backward compatibility. Use proof_urls for multiple files.';
