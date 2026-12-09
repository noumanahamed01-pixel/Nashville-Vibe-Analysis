import csv
from pathlib import Path
import sys
import pandas as pd

# define  the 5 expected files in the data/raw directory
EXPECTED_FILES ={
    "business_raw.csv",
    "checkin_raw.csv",
    "review_raw.csv",
    "tip_raw.csv",
    "user_raw.csv"
}
for file in EXPECTED_FILES:
    if not Path(f"data/raw/{file}").exists():
        print(f"Warning: Expected file {file} not found in data/raw directory.")    

# Increase the CSV field size limit to handle large text fields
sys.setrecursionlimit(2000)
csv.field_size_limit(sys.maxsize)

def profile_csvs(data_dir):
    path = Path(data_dir)
    if not path.exists():
        print(f"Directory not found: {data_dir}")
        return

    for csv_file in path.glob("*.csv"):
        print(f"--- Profiling: {csv_file.name} ---", flush=True)
        try:
            with open(csv_file, mode='r', encoding='utf-8', errors='replace') as f:
                reader = csv.reader(f)
                headers = next(reader, None)
                row_count = sum(1 for _ in reader)
                # missing values calculate nulls percentage, as values can be 'null' or empty or None or NaN.
                df=pd.read_csv(csv_file)
                nulls_count = df.isnull().sum()
                nulls_percentage = df.isnull().mean() * 100
                print(f"Nulls percentage:\n{nulls_percentage}\n")
                print(f"Columns: {headers}\n")
                print(f"Column_count: {len(headers) if headers else 0}\n")
                 # Duplicate detection
                duplicate_rows = df.duplicated().sum()
                print(f"Duplicate rows: {duplicate_rows}\n")
                print(f"Total rows: {row_count}\n")
               
        except Exception as e:
            print(f"Error reading {csv_file.name}: {e}\n")
            # error handling: log the error and return faliure status
            return False

if __name__ == "__main__":
    target_dir = sys.argv[1] if len(sys.argv) > 1 else 'data/raw'
    profile_csvs(target_dir)