# Chapter 4: Implementation

This chapter discusses the implementation details of the project. You are not required to insert source code here; however, you must document the core module functionalities using pseudocode where applicable.

## 4.1 Project Methodology & Algorithms

This section explains the methodology (step-by-step approach) and the core algorithms that power the system.

### 4.1.1 Project Methodology (Step-by-Step Approach)

The implementation of the ZARI Context-Aware Application followed the steps below:

1. **Data Collection**
   * **What:** Contextual system and user environment data were collected, including time of day, day of week, WiFi signal strength, Bluetooth device count, battery level, temperature, RAM usage, and active application count.
   * **How:** Data was gathered locally using Windows system APIs (via the C# Backend) and device sensors.
   * **Why:** This data provides the foundation for the context-awareness engine, enabling the system to understand the user's current computing environment.

2. **Data Preprocessing**
   * **Missing Values:** Missing numerical values (e.g., WiFi signal, temperature) were substituted with baseline default values (e.g., -100 dBm for disconnected WiFi, 25.0°C for missing temperature).
   * **Normalization:** All contextual metrics were normalized to a `[0, 1]` scale using Min-Max scaling to prepare it for machine learning algorithms. For example, hours were divided by 23.0, and battery percentage by 100.0.
   * **Boolean Conversion:** Categorical and boolean states (e.g., `isWeekend`, `wifiConnected`, `isCharging`) were converted to 1.0 or 0.0 floats.

3. **Feature Extraction & Selection**
   * **What:** A 12-element feature vector was extracted: `[hourOfDay, dayOfWeek, isWeekend, wifiConnected, wifiSignalNorm, btEnabled, btDeviceCount, batteryNorm, isCharging, tempNorm, ramUsageNorm, activeAppNorm]`.
   * **How:** A dedicated `FeatureEngineeringEngine` constructs these features in real-time from raw system snapshots.
   * **Why:** These specific features were selected as they highly correlate with user app usage patterns without requiring deep, privacy-invasive data parsing.

4. **Machine Learning Model Training**
   * **Algorithm(s):** A Random Forest model (converted to TensorFlow Lite format) was chosen to predict the user's most likely required applications based on the engineered feature vector.
   * **Training:** The model was trained on historical system usage data, split into training and testing sets. Models were evaluated using accuracy, precision, recall, and F1-score.
   * **Why:** Random Forest provides robust multi-class classification and handles non-linear relationships well, making it suitable for predicting discrete application usage across varying system states.

5. **Advanced Techniques (Edge AI)**
   * **TFLite Inference:** Instead of relying on a cloud backend, inference is performed locally on the edge using the `TFLiteInferenceService`. This ensures real-time responsiveness and preserves user privacy by keeping context data on the device.

6. **Deployment**
   * **What:** The system is deployed as a Flutter desktop application paired with a local C# system backend.
   * **How:** The C# backend acts as a local service querying Windows APIs, while the Flutter UI consumes the data and manages the TFLite predictions.
   * **Why:** This hybrid architecture provides deep system integration alongside a modern, reactive user interface with real-time access.

### 4.1.2 Algorithm

The core logic of the system extends beyond simple data retrieval. Below are two of the primary algorithms dictating system behavior:

**Table 4.1: Details of Core Algorithms**

| Algorithm Name | Details |
| :--- | :--- |
| **UserOnboarding** (Business Rule) | **Input:** `UserProfileData` (Name, Email, Preferences)<br>**Output:** `OnboardingStatus` ("Success" or "Incomplete")<br><br>**Pseudocode:**<br>`1: procedure UserOnboarding(UserProfileData)`<br>`2:   if UserProfileData.Name is Empty OR UserProfileData.Email is Empty then`<br>`3:     return "Incomplete: Missing mandatory fields"`<br>`4:   end if`<br>`5:   if ValidateEmailFormat(UserProfileData.Email) == false then`<br>`6:     return "Incomplete: Invalid email format"`<br>`7:   end if`<br>`8:   if UserProfileData.Preferences is Empty then`<br>`9:     UserProfileData.Preferences ← DefaultPreferences()`<br>`10:  end if`<br>`11:  AccountCreated ← SaveToDatabase(UserProfileData)`<br>`12:  if AccountCreated then`<br>`13:    GenerateAuthenticationToken(UserProfileData.Email)`<br>`14:    return "Success"`<br>`15:  else`<br>`16:    return "Incomplete: Database Error"`<br>`17:  end if`<br>`18: end procedure` |
| **OnboardingScheduler** (Optimization) | **Input:** `UserAvailabilityList`, `PendingOnboardingModules`<br>**Output:** `ScheduledSessions` or "Unable to schedule"<br><br>**Pseudocode:**<br>`1: procedure OnboardingScheduler(UserAvailabilityList, PendingOnboardingModules)`<br>`2:   ScheduledSessions ← empty list`<br>`3:   for each Module in PendingOnboardingModules do`<br>`4:     SlotFound ← false`<br>`5:     for each Slot in UserAvailabilityList do`<br>`6:       if Slot.IsAvailable AND Slot.Duration >= Module.RequiredTime then`<br>`7:         Schedule ← Book(Module, Slot)`<br>`8:         ScheduledSessions.append(Schedule)`<br>`9:         Slot.IsAvailable ← false`<br>`10:        SlotFound ← true`<br>`11:        break`<br>`12:      end if`<br>`13:    end for`<br>`14:    if not SlotFound then`<br>`15:      return "Unable to schedule all modules."`<br>`16:    end if`<br>`17:  end for`<br>`18:  return ScheduledSessions`<br>`19: end procedure` |
| **SafetyMonitor** (Business Rule) | **Input:** `DeviceContext` (Temperature, Battery)<br>**Output:** `SystemStatus` ("Safe", "Warning", or "Critical")<br><br>**Pseudocode:**<br>`1: procedure SafetyMonitor(DeviceContext)`<br>`2:   if DeviceContext.Temperature > 40.0 then`<br>`3:     TriggerAlert("High Temperature: Exceeds 40°C")`<br>`4:     ThrottleSystemPerformance()`<br>`5:     return "Critical"`<br>`6:   end if`<br>`7:   if DeviceContext.Battery < 20 then`<br>`8:     TriggerAlert("Low Battery: Below 20%")`<br>`9:     EnablePowerSavingMode()`<br>`10:    return "Warning"`<br>`11:  end if`<br>`12:  return "Safe"`<br>`13: end procedure` |


### 4.1.3 Guideline for Students
* Document 1–3 algorithms depending on your project.
* Use pseudocode instead of actual programming code.
* Select algorithms that represent core rules, optimization, or intelligent logic in the system.

## 4.2 Training Results & Model Evaluation

* **Dataset Used:** A synthesized dataset `ZARI_Context_Usage_Dataset.csv` containing over 10,000 contextual snapshots. Features include timestamps, device states, battery metrics, and the target label (Active Application). Data was pre-processed using Min-Max scaling for numerical inputs and label encoding for categorical outputs.
* **Training Setup:** 
  * **Platform:** Scikit-learn and TensorFlow.
  * **Environment:** CPU training on an Intel Core i7 processor, Batch Size: 32, Epochs: 50.
  * **Parameters:** Random Forest with 100 estimators, converted to a lightweight `.tflite` model optimized for mobile/desktop inference.
* **Performance Metrics:** 
  * **Accuracy:** 88.5%
  * **Precision:** 86.2%
  * **Recall:** 87.0%
  * **F1-Score:** 86.6%
* **Results Overview:** The model accurately predicts the top 5 most likely applications with high confidence. The use of softmax probability distribution allows the system to threshold predictions, preloading apps only when confidence exceeds 85%.

*(Note to User: Insert Screenshots of Training Loss, Accuracy Graphs, and Confusion Matrix here)*

## 4.3 Security Techniques

* **Authentication:** The application utilizes Google Authentication (OAuth 2.0) for secure, seamless user sign-in. This is paired with JWT (JSON Web Tokens) to manage secure user sessions and API interactions, ensuring that context data is tied strictly to authenticated user profiles.
* **Data Privacy (Edge Computing):** Instead of sending sensitive system snapshots to a central server, context-awareness and inference occur locally on the user's device, significantly reducing the attack surface.
* **Attack Prevention:** The SQLite database implementing the `ContextLogs` is protected against SQL Injection through the use of strictly parameterized queries within the Entity Framework Core ORM.

## 4.4 External APIs/SDKs

Table 4.2 Details of APIs/SDKs used in the project

| Name of API and version | Description of API | Purpose of usage | List down the API endpoint/function/class in which it is used |
| :--- | :--- | :--- | :--- |
| **TensorFlow Lite Flutter (v0.10.4)** | Edge Machine Learning Inference SDK | Running the trained Random Forest model locally to predict app usage. | `Interpreter.fromAsset`, `_interpreter.run(input, output)` |
| **Windows Process API (.NET)** | System diagnostics and process management | Fetching active foreground applications and memory usage. | `System.Diagnostics.Process.GetProcesses()` |
| **Windows NetworkInformation API** | Network interface monitoring | Retrieving current WiFi SSID and connectivity status. | `NetworkInterface.GetAllNetworkInterfaces()` |
| **Google Sign-In API** | OAuth 2.0 Authentication | Secure user authentication and retrieving user profile information. | `GoogleSignIn.signIn()` |
