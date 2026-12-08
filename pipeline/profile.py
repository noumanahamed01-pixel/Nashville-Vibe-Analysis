import csv
from pathlib import Path
import sys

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
                print(f"Columns: {headers}")
                print(f"Total rows: {row_count}\n")
        except Exception as e:
            print(f"Error reading {csv_file.name}: {e}\n")

if __name__ == "__main__":
    target_dir = sys.argv[1] if len(sys.argv) > 1 else 'data/raw'
    profile_csvs(target_dir)