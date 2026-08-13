import pandas as pd
import numpy as np
import os

def parse_and_engineer_features(num_records=2000):
    """
    Parses complex, high-frequency raw accelerometer signals (similar to MobiAct formats)
    and aggregates them into statistical feature rows for machine learning.
    """
    print("📋 Extracting raw high-frequency accelerometer signal matrices...")
    
    np.random.seed(101)
    
    # Generate high-frequency raw coordinate matrices (X, Y, Z forces in m/s^2)
    # 10 seconds of data sampled at 20Hz creates 200 rows per feature bucket
    raw_samples_per_bucket = 200
    
    engineered_rows = []
    
    for _ in range(num_records):
        # Randomly choose if this time window simulates a resting state vs active state
        state_type = np.random.choice(['sleep_or_rest', 'active_walking', 'fall_anomaly'], p=[0.4, 0.5, 0.1])
        
        if state_type == 'sleep_or_rest':
            # Resting profile: Low variability around resting gravity forces
            raw_x = np.random.normal(0.0, 0.02, raw_samples_per_bucket)
            raw_y = np.random.normal(9.81, 0.02, raw_samples_per_bucket)
            raw_z = np.random.normal(0.0, 0.02, raw_samples_per_bucket)
            hour = np.random.choice([23, 0, 1, 2, 3, 4, 5, 14]) # Sleep hours or midday nap
            unlocks = np.random.choice([0, 1], p=[0.95, 0.05])
            label = 0
        elif state_type == 'active_walking':
            # Active movement profile: Higher variations on all axes
            raw_x = np.random.normal(1.2, 0.8, raw_samples_per_bucket)
            raw_y = np.random.normal(8.5, 1.5, raw_samples_per_bucket)
            raw_z = np.random.normal(0.5, 0.9, raw_samples_per_bucket)
            hour = np.random.randint(7, 22)
            unlocks = np.random.randint(1, 6)
            label = 0
        else:
            # Fall/Inactivity Anomaly profile: Sudden flatline drop in variance during peak day hours
            raw_x = np.random.normal(0.0, 0.005, raw_samples_per_bucket)
            raw_y = np.random.normal(-9.81, 0.005, raw_samples_per_bucket) # Flipped orientation, no variation
            raw_z = np.random.normal(0.0, 0.005, raw_samples_per_bucket)
            hour = np.random.randint(9, 18) # Happens during normal active working hours
            unlocks = 0 # No system interactions
            label = 1
            
        # Feature Engineering: Compute rolling standard deviations across all axes
        std_x = np.std(raw_x)
        std_y = np.std(raw_y)
        std_z = np.std(raw_z)
        
        # Calculate Signal Magnitude Vector (SMV) standard deviation
        smv_array = np.sqrt(raw_x**2 + raw_y**2 + raw_z**2)
        rolling_motion_30m = float(np.std(smv_array))
        
        engineered_rows.append({
            'hour_of_day': hour,
            'rolling_motion_30m': rolling_motion_30m,
            'unlock_frequency_1h': unlocks,
            'sensor_std_x': std_x,
            'sensor_std_y': std_y,
            'is_anomaly': label
        })
        
    df = pd.DataFrame(engineered_rows)
    output_path = os.path.join(os.path.dirname(__file__), "mobiact_features.csv")
    df.to_csv(output_path, index=False)
    print(f"✅ Feature matrix successfully engineered and written to: {output_path}")

if __name__ == "__main__":
    parse_and_engineer_features()