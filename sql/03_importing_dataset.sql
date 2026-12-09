--- This file contains the SQL statements to import the raw data into the raw schema by using the COPY command.
copy raw.business from 'C:/Nashville-Vibe-Analysis/Nashville-Vibe-Analysis/data/raw/business_raw.csv'
with (format csv, header True);

copy raw.checkin from 'C:/Nashville-Vibe-Analysis/Nashville-Vibe-Analysis/data/raw/checkin_raw.csv'
with (format csv, header True);

copy raw.review from 'C:/Nashville-Vibe-Analysis/Nashville-Vibe-Analysis/data/raw/review_raw.csv'
with (format csv, header True);

copy raw.tip from 'C:/Nashville-Vibe-Analysis/Nashville-Vibe-Analysis/data/raw/tip_raw.csv'
with (format csv, header True);

copy raw.user from 'C:/Nashville-Vibe-Analysis/Nashville-Vibe-Analysis/data/raw/user_raw.csv'
with (format csv, header True);

