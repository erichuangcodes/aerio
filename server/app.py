from flask import Flask, request, jsonify
import json
from datetime import datetime
import os

app = Flask(__name__)

# Data file paths — these will be created in a local 'data/' directory
DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
JSON_PATH = os.path.join(DATA_DIR, 'aqi_data.json')
FAN_SPEED_PATH = os.path.join(DATA_DIR, 'volume_data.json')

# Ensure the data directory exists
os.makedirs(DATA_DIR, exist_ok=True)

# Initialize fan speed file if it doesn't exist
if not os.path.exists(FAN_SPEED_PATH):
    with open(FAN_SPEED_PATH, 'w') as f:
        json.dump({"speed": 128}, f)


@app.route('/fan_speed', methods=['POST', 'GET'])
def handle_fan_speed():
    try:
        if request.method == 'POST':
            data = request.json
            new_speed = data.get('speed', 128)
            print(f"Received speed update: {new_speed}")

            if 0 <= new_speed <= 255:
                with open(FAN_SPEED_PATH, 'w') as f:
                    json.dump({"speed": new_speed}, f)
                return {"status": "success"}, 200
            return {"error": "Invalid speed value"}, 400

        elif request.method == 'GET':
            with open(FAN_SPEED_PATH, 'r') as f:
                data = json.load(f)
                print(f"Sending speed update: {data}")
            return jsonify(data), 200

    except Exception as e:
        return {"error": str(e)}, 500


@app.route('/sensor', methods=['POST'])
def handle_sensor():
    try:
        data = request.json
        data['server_time'] = datetime.utcnow().isoformat() + "Z"

        with open(JSON_PATH, 'w') as f:
            json.dump(data, f, indent=2)

        print(f"Received: VOC={data.get('vocIndex')}, Raw={data.get('airQualityRaw')}")
        return {"status": "success"}, 200

    except Exception as e:
        print(f"Error: {str(e)}")
        return {"error": str(e)}, 500


if __name__ == '__main__':
    print("Starting Aerio server on port 8080...")
    app.run(host='0.0.0.0', port=8080)
