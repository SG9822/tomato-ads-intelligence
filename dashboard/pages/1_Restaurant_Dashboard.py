
from pathlib import Path
import sys
import runpy

# Locate the dashboard directory
DASHBOARD_DIR = Path(__file__).resolve().parent.parent

# Ensure existing dashboard modules can be imported
if str(DASHBOARD_DIR) not in sys.path:
    sys.path.insert(0, str(DASHBOARD_DIR))

# Run the existing restaurant dashboard
runpy.run_path(
    str(DASHBOARD_DIR / "restaurant_dashboard.py"),
    run_name="__main__"
)
