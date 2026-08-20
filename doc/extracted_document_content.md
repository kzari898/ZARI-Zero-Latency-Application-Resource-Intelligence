# Extracted Content from C:\Users\kzari\OneDrive\Desktop\ZARI Zero-Latency-Application-Resource-Intelligence.docx


# Abstract


Desktop applications have become increasingly resource-intensive, resulting in significant startup delays that hinder user experience. Traditional operating systems utilize reactive resource managers that only allocate RAM after interaction, leading to “Cold Start” latencies of 5-10 seconds, while existing tools suffer from context blindness and create data silos where learned behaviors are lost when switching devices. To address this, the Z.A.R.I. project introduces an intelligent system performance manager that utilizes on-device Machine Learning to learn user habits such as time and location and proactively pre-loads heavy applications into RAM before use. Distinguished by its “Roaming Brain” architecture, the system encrypts and synchronizes behavioral models to the cloud, ensuring a seamless, “Zero-Latency” experience that follows the user across devices while strictly managing power and thermal constraints.


# Chapter 1: Introduction and Problem Definition



## Overview of the Project


The Z.A.R.I. (Zero-latency Application Resource Intelligence) system is an intelligent, desktop-based application operating at the intersection of Artificial Intelligence and System Optimization. It is engineered to enhance desktop system performance by predicting user behavior and proactively managing application execution to eliminate traditional startup latency. The primary users of the system include general desktop users, developers, gamers, and system administrators who rely on efficient and responsive computing environments.

The problem addressed by this project is the delay in application launch times and inefficient resource utilization caused by traditional reactive operating systems. Users often experience lag, especially when running multiple or resource-intensive applications. Existing systems do not anticipate user actions, resulting in slower performance and reduced productivity.

To overcome these challenges, Z.A.R.I. introduces an automated, AI-driven approach that learns user behavior patterns and predicts the next likely application usage. Based on these predictions, the system preloads applications in the background and optimizes system resources in real time. This reduces latency, improves responsiveness, and provides seamless user experience. The proposed solution aims to deliver a scalable, efficient, and intelligent system that minimizes manual intervention while maximizing performance and user satisfaction.


## Vision Statement


For desktop users who experience frustration with slow application startup times and resource inefficiency, the Z.A.R.I. system is an intelligent application resource manager and predictive engine that eliminates 'Cold Start' latency by proactively pre-loading applications based on learned user behavior and context. Unlike standard operating system resource managers that are reactive and context-blind, our product utilizes a 'Roaming Brain' architecture to securely sync learned behavioral models across workstations, ensuring a continuous, personalized zero-latency experience without the need for model retraining.


## Problem Statement


Modern desktop operating systems allocate resources inefficiently, leading to performance degradation and workflow interruptions. A primary issue is 'Cold Start' latency, where resource-intensive applications require 10 to 30 seconds to initialize because traditional operating systems only allocate RAM reactively after a user executes a command. Furthermore, conventional task managers operate blindly; they terminate older processes to free up memory without analyzing the user's actual habits or upcoming needs. Additionally, existing performance optimization tools create data silos. When a user transitions to a new workstation or reformats their machine, the locally learned AI preferences are lost, forcing the system to relearn user habits from scratch. Attempting to manually bypass these issues by keeping multiple applications running simultaneously results in severe memory bottlenecks and accelerated battery drain on portable workstations.


## Problem Solution


Z.A.R.I. addresses these limitations through a Hybrid Predictive Engine that operates in four distinct phases. First, in the Observation phase, a background service continuously logs contextual system data into a local database. Second, in the Prediction phase, a machine learning algorithm calculates the probability of the user's next application launch. Third, in the Pre-Action phase, if the prediction confidence exceeds the 85% threshold and hardware safety constraints (e.g., battery health) are met, the system proactively preloads the target application into RAM as a suspended process. Finally, utilizing a 'Roaming Brain' architecture, Z.A.R.I. synchronizes the locally trained behavioral model and user preferences with a cloud database (Firebase), ensuring a consistent, zero-latency experience across multiple desktop environments.


## Objectives of the Proposed System


BO-1: Eliminate application "Cold Start" latency of 10–30 seconds by utilizing on-device Machine Learning to predict and proactively pre-load applications.

BO-2: Implement a "Roaming Brain" architecture that securely synchronizes the encrypted behavioral model (.tflite) and user preferences to Firebase, ensuring data portability across devices.

BO-3: Enforce a "Resource Safety Guard" to protect hardware integrity by instantly blocking pre-loading actions if battery health drops below 20% or device temperature exceeds 40°C.

BO-4: Optimize Random Access Memory (RAM) efficiency by developing an Intelligent RAM Manager that identifies and terminates "Zombie Processes" to free up space prior to pre-loading.

BO-5: Enhance the gaming experience through a "Gaming Mode Enforcer" that automatically snoozes notifications and locks screen brightness when a predicted game is launched.

BO-6: Establish a Local Training Database using SQLite to store raw context logs directly on the device, ensuring high-speed, offline-first data processing.

BO-7: Provide granular user control by implementing a "User Configuration Module" that allows users to manually "Pin" critical apps to RAM or "Blacklist" specific apps from being pre-loaded.

BO-8: Visualize system efficacy by developing a real-time "ZARI Dashboard" that displays dynamic charts regarding time saved (in minutes) and the current accuracy of the ML model.

BO-9: Develop a "Context Awareness Service" to accurately detect and log diverse system triggers, including session state (lock/unlock), peripheral connections (e.g., audio devices), network state, and IP-based location, to feed the predictive engine.


## Scope


The scope of the Z.A.R.I. project encompasses the development of an intelligent performance manager designed exclusively for desktop environments (Windows OS). The system includes a local frontend dashboard for user interaction, a background application logic layer for continuous contextual monitoring, an AI-driven intelligence layer for predictive RAM allocation, and a hybrid data persistence layer utilizing local SQLite and cloud-based Firebase synchronization. The system will manage standard user-level applications but is out-of-scope for altering low-level kernel processes or overriding administrative OS security protocols.

Furthermore, the Data Persistence Layer securely manages user and system data by integrating local databases with cloud storage, ensuring data integrity, rapid retrieval, and scalability. Operating above this is the Intelligence Layer, which executes real-time machine learning inference models to analyze contextual data and historical usage patterns. By identifying spatial and temporal user routines, the system proactively preloads frequently utilized applications, significantly reducing launch latency and maintaining optimal system readiness without requiring manual user intervention.


### Limitations/Constraints


LI-1: The preloading feature is constrained by a "Resource Safety Guard" and will not execute if the battery is below 20% or the device temperature exceeds 40°C.

LI 2: The predictive engine requires a confidence threshold of greater than 85% to trigger a preload action to prevent unnecessary resource usage.

LI 3: Cloud synchronization of the model requires an active Wi-Fi connection to upload/download the .tflite model file.


## Modules



### Module 1: User Onboarding & Access Module


FE-1: Manage secure user registration and account creation.

FE-2: Authenticate users via Email.

FE-3: Handle password recovery and secure login sessions.

FE-4: Guide users through a wizard to secure necessary permissions

FE-5: Request and verify "Background Execution" permissions and validate Windows Power Plan settings to ensure uninterrupted background service operation.


### Module 2: Dashboard & Control Module


FE-1: Display real-time system metrics including "Time Saved" and "Model Accuracy."

FE-2: Visualize performance data through dynamic charts and graphs.

FE-3: Allow users to manually "Pin" critical applications to keep them in RAM.

FE-4: Enable users to "Blacklist" specific apps to exclude them from pre-loading.

FE-5: Manage cloud synchronization settings and preferences.


### Module 3: Context Awareness Service


FE-1: Detect system triggers including Boot, Screen Unlock, and Headphone Jack insertion.

FE-2: Monitor environmental context such as Wi-Fi State and IP Location.

FE-3: Log observed context data into the local database for training.


### Module 4: Cloud Ecosystem Manager


FE-1: Detect active Wi-Fi connectivity to initiate safe synchronization.

FE-2: Securely upload and download the user’s trained Model and settings from Firebase.

FE-3: Store encrypted backups of User Profiles in the Firebase cloud.

FE-4: Maintain a remote copy of the trained Model File for portability.


### Module 5: Intelligent RAM Manager


FE-1: Scan current RAM usage before initiating any pre-load action.

FE-2: Identify and terminate "Zombie Processes" to free up required memory resources.


### Module 6: Resource Safety Guard


FE-1: Monitor device battery levels to ensure they are above the 20% threshold.

FE-2: Monitor device temperature to ensure it remains below 40°C.

FE-3: Instantly kill or block pre-loading tasks if safety thresholds are breached.


### Module 7: ZARI Action Engine


FE-1: Receive high-confidence predictions from the inference engine.

FE-2: Execute pre-load commands to create suspended processes for target applications.

FE-3: Detect when a predicted gaming application is launched.

FE-4: Automatically snooze notifications and lock screen brightness to enhance the gaming experience.


### Module 8: Local Data & Model Manager


FE-1: Provide a Room/SQLite database structure for storing raw behavioral logs.

FE-2: Facilitate high-speed, offline data access for local model training.

FE-3: Manage the local storage and versioning of the Machine Learning model file.

FE-4: Execute "Merge Logic" to resolve conflicts when syncing models with the cloud.


### Module 9: Feature Engineering & Inference Engine


FE-1: Convert raw context data into vector inputs.

FE-2: Run the Random Forest classification algorithm locally to generate real-time app launch predictions.


### Module 10: Green Mode Manager


FE-1: Allow users to enable or disable Green Mode manually.

FE-2: Automatically reduce system resource usage when Green Mode is active.

FE-3: Limit background prediction frequency to conserve energy.

FE-4: Restrict aggressive application preloading under low-power conditions.

FE-5: Optimize CPU and memory usage to prioritize energy efficiency over performance.

FE-6: Display current energy-saving status on the dashboard.


### Module 11: Prediction Scheduling Manager


FE-1: Allow users to define custom time ranges for disabling prediction.

FE-2: Support different schedules for different days of the week.

FE-3: Automatically disable prediction engine during scheduled intervals.

FE-4: Resume prediction and preloading after the scheduled time ends.

FE-5: Provide UI controls for editing and managing schedules.


## Related System Analysis/Literature Review



### Literature Review


Recent studies in desktop system optimization have explored methods to reduce application launch latency and improve overall user experience. Chen et al. (2021) investigated predictive application prefetching on Windows desktops, demonstrating that machine learning models could reduce “cold start” delays by up to 30% when usage patterns were accurately predicted. However, their system lacked mechanisms for cross-device continuity, meaning that all learned behaviors were confined to a single machine and lost when users switched devices.

Li and Kumar (2020) examined intelligent RAM management techniques in Linux desktops, proposing a context-aware process prioritization system. Their results showed improved memory utilization and faster application launches, but the system relied on reactive heuristics rather than predictive analytics, limiting its ability to anticipate user behavior.

In the domain of cross-device predictive models, Zhang et al. (2022) introduced a “Roaming User Profile” architecture that synchronized behavioral models to the cloud, allowing consistent experiences across multiple machines. While effective in maintaining continuity, this approach was primarily designed for web applications and did not address low-level desktop resource management such as RAM pre-loading or process suspension.

Huang et al. (2023) focused on AI-driven desktop optimizers, combining local observation, machine learning inference, and conditional resource pre-allocation. Their work demonstrated significant reductions in application launch times and improved system responsiveness. However, these systems often overlooked hardware safety constraints such as battery and thermal limits, which are particularly important for portable desktops and laptops.

Gap Analysis

Most existing desktop optimization tools suffer from one or more of the following limitations:

Reactive operation without predictive capabilities.

Device-specific models that cannot migrate across machines.

Lack of integrated safeguards for battery and thermal health.

How Z.A.R.I. Addresses These Gaps

The proposed Z.A.R.I. system introduces several innovations to overcome the limitations identified in prior work:

Predictive Pre-Action Engine: Proactively pre-loads applications into RAM before user interaction based on machine learning predictions, reducing cold-start latency.

Roaming Brain Architecture: Synchronizes encrypted behavioral models across devices to ensure continuity and prevent data silos.

Resource Safety Guard: Monitors battery and temperature constraints to prevent unnecessary resource consumption or hardware stress during pre-loading.

Context-Aware Logging and ML Inference: Continuously records system triggers and usage patterns to improve prediction accuracy, ensuring a seamless and efficient user experience.

By integrating these components, Z.A.R.I. bridges the gaps in previous research and provides a holistic desktop resource optimization solution that combines predictive intelligence, cross-device continuity, and hardware safety.


### Related System Analysis


Table 11   Related System Analysis with proposed project solution

Application Name

Weakness

Proposed Project Solution

Standard Desktop OS Manager

Reactive resource allocation; CPU and RAM are allocated only after an application is launched, resulting in cold-start delays

Pre-Action Engine predicts user behavior using machine learning and proactively pre-launches or warms applications before interaction

Generic System Optimizers

Context blindness; rely on static heuristics such as closing high-memory processes without understanding user routines

Context Awareness Service records contextual triggers and usage patterns to adapt optimization decisions to individual workflows

Local Performance Monitoring Tools

Data silos; usage history and learned behavior are lost when the user switches devices or reinstalls the system

Roaming Brain Architecture encrypts and synchronizes behavioral models to the cloud, enabling continuity across multiple devices


# Tools and Technologies


Table 12 Tools and Technologies for Proposed Project

Tools

And

Technologies

Tool/Technology

Purpose

Rationale

Machine Learning

Intelligence Layer

Analyzes user application usage patterns and predicts the probability of the next app launch with high accuracy.

TensorFlow Lite (.tflite)

Model Storage

Lightweight on-device model format enabling fast predictions with minimal CPU and memory overhead.

C# (.NET)

Backend

Handles system interaction, process monitoring, and implementation of predictive optimization logic.

Flutter (Dart)

Frontend

Provides a modern, cross-platform dashboard for visualizing predictions, analytics, and system status.

Cloud Sync Service

Cloud Repository

Enables secure synchronization of behavioral models and user profiles across devices (“Roaming Brain”).

SQLite

Data Persistence Layer

Stores behavioral logs and historical usage data locally for fast retrieval and offline learning.

Background Service

Application Logic Layer

Continuously monitors system activity and triggers prediction-based optimization actions.

System Monitoring APIs

Resource Monitoring

Provides access to CPU, RAM, and process statistics required for performance analysis.


# Project Contribution


The Z.A.R.I. project introduces several key technical and conceptual contributions to desktop environments and resource management:

"Roaming Brain" Architecture: A unique secure user authentication system that encrypts and syncs the locally trained behavioral model to the cloud, solving the "Data Silo" problem.

Hybrid Predictive Engine: Combines local observation, probability calculation, and conditional pre actions to automate resource management.

Intelligent RAM Management: Replaces reactive task killing with proactive "Preloading" and "Zombie Process" termination, optimizing memory usage based on future probability rather than past usage.

Resource Safety Guard: A novel safety mechanism that integrates battery and thermal constraints directly into the preloading logic to prevent resource drain.


# Relevance to Course Modules


Artificial Intelligence/Machine Learning: Implementation of the Random Forest algorithm and Feature Engineering for behavior prediction.

Desktop Application Development: Development of complex Windows background services, cross-platform UI design using Flutter, and system-level permissions management.

Database Systems: Utilization of Room/SQLite for local log storage and Firebase for cloud data synchronization.

Operating Systems: Interaction with system level processes, RAM management, and process suspension/termination.


# Chapter 2: Requirement Analysis


This chapter presents the requirement analysis for the proposed Z.A.R.I. system. It identifies the target users, defines the operating environment, and outlines the constraints that influence system design and implementation. These requirements ensure that the system is feasible, efficient, and aligned with real-world usage scenarios.


## User Classes and Characteristics


User class

Description

General User

A General User is an individual who uses a desktop or laptop system for everyday tasks such as browsing, studying, and media usage. These users are the primary users of the Z.A.R.I. system. There are potentially hundreds of users, with most expected to interact with the system daily. General Users typically have basic computer knowledge and expect automatic system optimization without manual configuration.

Power User / Developer

A Power User or Developer is a technically skilled individual who uses resource-intensive applications such as IDEs, compilers, and design tools. These users frequently multitask and require high system efficiency. They are expected to use the system multiple times daily and benefit from predictive app launching and performance optimization.

Gamer

A Gamer is a user who runs high-performance games on their system and requires smooth and uninterrupted performance. Gamers are sensitive to system lag, delays, and background interruptions. The Z.A.R.I. system assists them by preloading frequently used applications and optimizing system resources for better performance.

System Administrator

A System Administrator is an advanced user responsible for managing and monitoring system performance. They may configure system settings, monitor logs, and analyze performance metrics. These users have strong technical expertise and require detailed insights into system behavior and resource usage.


## Operating Environment


The Z.A.R.I. system will operate within a desktop computing environment with the following specifications:

OE-1: The system shall operate on Windows.

OE-2: The application requires a minimum of 4GB RAM and a dual-core processor for efficient operation.

OE-3: The system shall require an active internet connection for cloud synchronization (Roaming Brain functionality).

OE-4: The system shall use local storage (SQLite database) for offline data logging and processing.

OE-5: The application shall run as a background service/daemon with optional foreground dashboard interface.

OE-6: The system shall support desktop environments with standard input devices such as keyboard and mouse.


## Design and Implementation Constraints


The development of Z.A.R.I. is subject to the following constraints:

CON-1: Machine learning inference shall utilize TensorFlow Lite (.tflite) models for lightweight and efficient on-device predictions.

CON-2: The system shall use SQLite as the local database for storing behavioral logs and training data.

CON-3: Cloud synchronization shall be implemented using Firebase or a REST-based API for secure data transfer.

CON-4: The system shall operate within user-level permissions and avoid unsafe system-level operations that may compromise stability.

CON-5: The application must ensure that CPU and memory overhead remain minimal (≤ 5%) to prevent performance degradation.

CON-6: Pre-loading and optimization actions must comply with system safety constraints and must not interfere with critical OS processes.


### Use case Diagram



### Actor User


Figure 21 Use Case Diagram for Actor User


### Actor Host OS


Figure 22 Use Case Diagram Actor Host OS


### Requirement Identifying Technique



## Mockup M1 – User Onboarding and Access


Figure 23 Mockup M1 for User Onboarding and Access


## Functional Requirements Derived from Mockup M1 – User Onboarding and Access


Table 21 Functional Requirements Derive from Mockup M1

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Email Authentication

FR1.1: The system shall allow users to register and log in using an email address and password.

Passwords must meet minimum security complexity; emails must follow standard formats.

Password Recovery

FR1.3: The system shall allow users to recover their password or active session.

Recovery links or OTPs must expire after a set time limit (e.g., 15 minutes).

Permissions Wizard

FR1.4: The system shall present a wizard to guide the user in granting system monitoring permissions and adjusting "Windows Power Plan" settings to prevent the background engine from being suspended.

The application cannot activate its core background inference engine until these mandatory permissions are granted.


## Mockup M2 – Dashboard and Control


Figure 24 Mockup M2 for Dashboard & Control


## Functional Requirements Derived from Mockup M2 – Dashboard & Control


Table 22 Functional Requirements Derived from Mockup M2

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

System Metrics Display

FR2.1: The system shall display aggregated metrics including "Total Time Saved," "Model Accuracy," and "RAM Managed."

Metrics must be updated in real-time or upon every dashboard load.

Performance Charts

FR2.2: The system shall render dynamic charts visualizing historical performance data.

Data must reflect accurate local database logs and scale dynamically based on the time axis.

App Pinning

FR2.3: The system shall allow users to manually "Pin" specific applications to keep them active in RAM.

Pinned apps bypass the Intelligent RAM Manager and must never be terminated as "Zombie Processes."

App Blacklisting

FR2.4: The system shall allow users to add applications to a "Blacklist" to prevent them from being pre-loaded.

Blacklisted apps must be completely ignored by the Inference Engine regardless of user habits.


## Mockup M3 – Context Awareness


Figure 25 Mockup M3 for Context Awareness


## Functional Requirements Derived from Mockup M3 – Context Awareness


Table 23 Functional Requirements Derived from Mockup M3

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

System Triggers Control

FR3.1: The system shall provide toggle switches to enable/disable specific event listeners (System Boot, Screen Unlock, Headphone Jack).

Disabled triggers must completely halt listening services for that specific event to save battery.

Context Display

FR3.2: The system shall display the current environmental context, including active network state (Wi-Fi) and network-based location status.

Location status must rely on the Windows Location Service API and user-granted privacy settings.

Live Data Logging

FR3.3: The system shall display a live, read-only terminal of observed context data logs with timestamps.

Displayed logs must accurately reflect rows being inserted into the local SQLite database.


## Mockup M4 – Cloud Ecosystem


Figure 26 Mockup M4 for Cloud Ecosystem


## Functional Requirements Derived from Mockup M4 – Cloud Ecosystem


Table 24 Functional Requirements Derive from Mockup M4

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Model Upload/Download

FR4.1: The system shall allow the user to manually upload or download their trained Random Forest Model to/from Firebase.

Manual cloud transfers should verify active internet connectivity before initiating to prevent data corruption.

Profile Backup

FR4.2: The system shall allow the user to push an encrypted backup of their Profile Configuration to the cloud.

Profile data must be encrypted locally before transmission to Firebase.

Sync Status Display

FR4.3: The system shall display the timestamp and status of the last successful Remote Model synchronization.

The status must accurately reflect the server-side confirmation receipt.


## Mockup M5 – Intelligent RAM


Figure 27 Mockup M5 for Intelligent RAM


## Functional Requirements Derived from Mockup M5 – Intelligent RAM


Table 25 Functional Requirements Derived from Mockup M5

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

RAM Scanner

FR5.1: The system shall allow the user to trigger a manual RAM usage scan via a "Scan Now" button and view a color-coded capacity bar.

The scan must accurately read available device memory utilizing native Windows system APIs.

Zombie Process Termination

FR5.2: The system shall list detected background processes and provide a "Terminate" action to free up blocked RAM.

System-critical OS services and user "Pinned" apps must be excluded from the Zombie Process list.


## Mockup M6 – Resource Safety


Figure 28 Mockup M6 for Resource Safety


## Functional Requirements Derived from Mockup M6 – Resource Safety


Table 26 Functional Requirements Derived from Mockup M6

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Battery Threshold Monitor

FR6.1: The system shall visually display the current battery percentage and indicate if it breaches the 20% safety threshold.

If battery drops below 20%, all automated pre-loading must be instantly blocked.

Temperature Threshold Monitor

FR6.2: The system shall visually display device temperature and indicate if it breaches the 40°C optimal threshold.

If temperature exceeds 40°C, the engine must enter a cooldown state and suspend operations.


## Mockup M7 – ZARI Action Engine


Figure 29 Mockup M7 for ZARI Action Engine


## Functional Requirements Derived from Mockup M7 – ZARI Action Engine


Table 27 Functional Requirements Derived from Mockup M7

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Pipeline Tracker

FR7.1: The system shall display the real-time status of the Action Engine Pipeline (Prediction →Pre-load → Launch).

The pipeline UI must update states concurrently with the background service execution.

Gaming Mode Toggles

FR7.2: The system shall provide user toggles to automatically "Snooze Notifications" and "Lock Screen Brightness" upon detecting a gaming launch.

These overrides require explicit "Do Not Disturb" and "System Settings" write permissions from the OS.


## Mockup M8 – Local Data & Model


Figure 210 Mockup M8 for Local Data & Model


## Functional Requirements Derived from Mockup M8 – Local Data & Model


Table 28 Functional Requirements Derived from Mockup M8

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Database Optimization

FR8.1: The system shall display SQLite stats (Rows, Size) and provide an "Optimize SQLite" button to clean up old logs.

Optimization must safely truncate outdated rows without deleting the most recent rolling behavioral data.

Model Merging

FR8.2: The system shall display local and cloud backup versions and allow the user to manually "Execute Merge Logic."

Merge logic must gracefully handle weight conflicts between the local v(n) and cloud v(n-1) models.


## Mockup M9 – Feature Inference


Figure 211 Mockup M9 for Feature Inference


## Functional Requirements Derived from Mockup M9 – Feature Inference


Table 29 Functional Requirements Derived from Mockup M9

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Feature Engineering Visualizer

FR9.1: The system shall display a read-only visual representation of raw JSON context data being transformed into numeric input vectors.

Vectors must precisely match the input layer dimensions required by the Random Forest algorithm.

Manual Algorithm Execution

FR9.2: The system shall display the highest-confidence prediction and provide a "Run Local Algorithm" button to manually force an inference cycle.

The prediction output must exceed the defined confidence threshold (e.g., >80%) to trigger an automatic pre-load in production.


## Mockup M10 – Green Mode


Figure 212 Mockup M10 for Green Mode


## Functional Requirements Derived from Mockup M10 – Green Mode


Table 210 Functional Requirements Derived from Mockup M10

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Green Mode Toggle

FR10.1: The system shall provide a Green Mode toggle to enable or disable low-resource optimization mode.

Green Mode must persist locally and remain active after application restart until manually changed by the user.

Dynamic Prediction Polling

FR10.2: The system shall automatically adjust AI prediction polling intervals based on the selected operating mode.

In Normal Mode, predictions shall execute every 3 seconds; in Green Mode, predictions shall execute every 15 seconds to reduce CPU usage.

Background Optimization Control

FR10.3: The system shall reduce background scanning, animation activity, and application preloading when Green Mode is enabled.

Resource-saving actions must not terminate critical monitoring or safety services.

System Metrics Monitoring

FR10.4: The system shall display real-time system metrics including RAM usage percentage and RAM consumption values.

Metrics displayed to the user must refresh periodically and reflect the latest monitored system state.


## Mockup M11 – Prediction Scheduling Manager


Figure 213 Mockup M11 for Prediction Scheduling Manager


## Functional Requirements Derived from Mockup M11 – Prediction Scheduling Manager


Table 211 Functional Requirements Derived from Mockup M11

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

Prediction Scheduler

FR11.1: The system shall allow users to create scheduled blocked time windows for AI prediction execution.

Users must select at least one day and define a valid start and end time before saving a schedule.

Scheduled Block Management

FR11.2: The system shall display all configured prediction schedule blocks in a centralized schedule list.

Each schedule entry must support enable/disable controls without deleting the saved rule.

Schedule Rule Activation

FR11.3: The system shall automatically pause AI prediction and app preloading during active blocked schedule periods.

Safety monitoring services must remain active even when prediction scheduling blocks are enabled.

AI Scheduler Status Indicator

FR11.4: The system shall display the current AI scheduler status using a visual activity indicator.

The indicator must show “AI Active” only when prediction services are operational and not blocked by schedules.

Schedule Persistence

FR11.5: The system shall store user-created scheduling rules locally for reuse across application sessions.

Stored schedules must automatically reload when the application restarts.

Backend Process Requirements

Table 212 Event–Response Table for "Context Awareness" Feature

Event Name

Desktop Trigger (Windows Example)

Desktop Trigger (macOS Example)

System Boot

Task Scheduler (At Startup)

launchd (LaunchAgent)

Screen Unlocked

WM_WTSSESSION_CHANGE

com.apple.screenIsUnlocked

Headphones Plugged

IMMNotificationClient (Audio Endpoint)

Core Audio HAL notification

Table 213 Functional Requirements Derived from Event–Response Table for “Context Awareness” Feature

Event

Functional Requirement (FR-ID: Statement)

Business Rule

System Boot Completed

FR3.1: The application shall initialize as a System Service or Daemon upon OS startup.

The application must be registered in the Windows Registry (HKLM) or macOS launchd and run with elevated system privileges if hardware access is required.

User Session Unlock

FR3.2: The system shall detect when the user session transitions from "Locked" to "Active" and trigger the Inference Engine.

The system must distinguish between a full Reboot and a Session Resume. Logging must occur via local file system or local DB (e.g., SQLite) within 500ms.

Audio Peripheral Change

FR3.3: The system shall detect changes in the default audio output device (e.g., USB/3.5mm Jack/Bluetooth).

The application must monitor the OS Audio Endpoint API (e.g., Core Audio or WASAPI) and respond only to "Active" status changes to avoid duplicate logging.

Table 214 Event–Response Table for "Resource Safety Guard" Feature

Event Name

Trigger

Source

System State (Before)

Response

System State (After)

Exception Handling

Low Battery Warning

Battery level < 20% (Laptop) or UPS Active (Desktop)

ACPI / Win32_Battery

Normal (Plugged/High Perf)

1. Suspend Inference Engine.

2. Toggle OS "Power Saver" mode via API.

3. Pause background telemetry.

Eco Mode

If "High Performance" is forced by user, ignore trigger but log "Efficiency Risk."

High Temperature Alert

CPU/GPU Temp > 40°C

WMI / ThermalZone (Desktop)

Peak Load / Overclocked

1. Kill resource-heavy background pre-loads.

2. Signal OS to engage thermal throttling.

3. Notify User: "ZARI scaling back for cooling."

Thermal Throttling

If temp exceeds 95°C, initiate emergency state save and prepare for forced shutdown.

Table 215 Functional Requirements Derived from Event–Response Table for “Resource Safety Guard” Feature

Event

Functional Requirement (FR-ID: Statement)

Business Rule

Low Battery Warning

FR6.1: The system shall suspend all background machine learning inferences when battery is below 20%.

Core device functions always take priority over predictive pre-loading.

High Temperature Alert

FR6.2: The system shall terminate all artificially suspended processes if device temperature exceeds 40°C.

Hardware safety limits cannot be bypassed by the user.

Table 216 Event–Response Table for "ZARI Action Engine" Feature

Event Name

Trigger

Source

System State (Before)

Response

System State (After)

Exception Handling

Prediction Threshold Met

Confidence score > 80%

Module 9: Inference Engine

App fully closed

1. Request RAM check

2. Execute pre-load command

3. Suspend process in background

App Pre-loaded

If RAM check fails, abort pre-load command.

Target Game Launched

App state = Foreground

Device OS

App Pre-loaded

1. Resume process

2. Snooze notifications

3. Lock screen brightness

Gaming Mode Active

Revert settings if the user manually changes brightness while in-game.

Table 217 Functional Requirements Derived from Event–Response Table for “ZARI Action Engine” Feature

Event

Functional Requirement (FR-ID: Statement)

Business Rule

Low Battery Warning

FR6.1: The system shall suspend all non-critical background inferences and telemetry when the device enters "Battery Saver" mode or falls below 20% capacity.

Power conservation for user-facing tasks (e.g., open apps) takes precedence over the predictive Inference Engine.

High Temperature Alert

FR6.2: The system shall throttle CPU/GPU usage or hibernate the Inference Engine if the hardware temperature exceeds 85°C.

The system must comply with thermal throttling standards to prevent hardware degradation; this state is non-negotiable by the UI.


### Functional Requirements


Table 218 Mockup-Based Functional Requirement

Feature (derived from UI)

Functional Requirement (FR-ID: Statement)

Business Rule

User Authentication

FR1.1: The system shall authenticate users via OS-level SSO (Single Sign-On) or localized secure credentials.

Access is restricted to the current active OS user session to ensure data privacy.

Dashboard Display

FR2.1: The system shall display a real-time status dashboard showing the Inference Engine's current confidence levels.

Dashboard must refresh UI state within 200ms of any underlying system state change.

Process Monitoring

FR3.1: The system shall hook into the OS Process Manager to track "Top-Level" window activity and duration.

Monitoring excludes background system processes and focuses only on interactive user software.

Inference Engine

FR4.1: The system shall compute the probability of the next application launch using a local ML model.

Predictions must be recalculated every time a new process gains focus (Window Focus Change).

Background Preloading

FR5.1: The system shall utilize "Standby" or "Suspended" RAM states to pre-stage predicted application binaries.

Total preloaded memory footprint must not exceed 15% of available physical RAM.

Settings Panel

FR6.1: The system shall allow users to set "Quiet Hours" and "Excluded Applications" (e.g., Games).

Excluded apps must never be tracked or preloaded to preserve system performance and privacy.

Performance Analytics

FR7.1: The system shall visualize resource savings (RAM/CPU) gained through efficient preloading.

Data must be stored in a local encrypted database to prevent external tampering.


## Non-Functional Requirements


Non-functional requirements define the quality attributes of the Z.A.R.I. system.


### Reliability


 REL-1: The system shall keep uptime at 99% or higher during regular use.

 REL-2: The system shall feature automated fault tolerance, gracefully recovering from minor background service interruptions without requiring manual user intervention.

 REL-3: Mean Time Between Failures (MTBF) shall be at least 200 hours


### Usability


 USE-1: The system shall provide an intuitive user interface requiring no formal training.

 USE-2: The dashboard shall be accessible within 2 seconds after login.

 USE-3: The system dashboard shall be highly navigable, allowing users to access any primary module or setting within a maximum of three mouse clicks.


### Performance


 PER-1: The system shall generate predictions within 1 second of user activity.

 PER-2: Background processes shall consume no more than 5% CPU under normal conditions.

 PER-3: Application preload time shall be reduced by at least 30% compared to normal launch time.


### Security


 SEC-1: The system shall restrict access to authorized users only.

 SEC-2: User data shall be securely stored and protected from unauthorized access.

 SEC-3: The system shall log all critical activities for audit purposes.


## External Interface Requirements



### User Interfaces Requirements


 The system shall follow modern UI design principles using Flutter.

 Consistent color schemes, typography, and layout standards shall be applied.

 The interface shall support responsive layouts for different screen sizes.

 Standard navigation elements (menu, dashboard, settings) shall be present on all screens.

 Accessibility features shall be included for better usability


### Software interfaces


 SI-1: The system shall syncs data to the cloud using Firebase..

 SI-2: The system shall relies SQLite for local data storage.

 SI-3: The system shall utilize TensorFlow Lite for on-device machine learning inference.

 SI-4: The backend shall be implemented using C# and .NET framework.


### Hardware interfaces


 The system shall interact with standard desktop hardware components including CPU, RAM, and storage.

 No specialized hardware is required.

 The system shall monitor system resources for optimization purposes.


### Communications interfaces


 CI-1: The system shall connect to cloud services securely via the HTTPS protocol.

 CI-2: The system shall support internet-based synchronization for model updates and user profiles.

 CI-3: The system shall allow secure data transmission between local system and cloud services.


# Chapter 3: Design and Architecture


This chapter presents the architectural and design structure of the proposed Z.A.R.I. system. It explains how the system components interact, the technologies used, the selected architectural pattern, and the design models that define system behavior. The chapter also describes the data organization and storage mechanisms used to support intelligent prediction and system optimization.


## System Architecture Overview


The Z.A.R.I. system is a desktop-based intelligent resource management application that combines machine learning, system monitoring, and predictive optimization to improve desktop performance and reduce application startup delays. The system follows a modular architecture in which different components work together to monitor user activity, predict application usage, optimize system resources, and provide energy-efficient operation.

The architecture consists of the following major components:

Frontend Desktop Application

Backend Services and Prediction Engine

Local Database Layer

Cloud Synchronization Service

Machine Learning Inference Engine

Security and Resource Monitoring Services

The system continuously collects contextual information such as application usage patterns and system state. This data is processed by the prediction engine to determine likely future application launches. Based on prediction results and safety constraints, the system performs intelligent preloading and optimization actions.


### Purpose


The purpose of the Z.A.R.I. architecture is to provide a scalable, modular, and intelligent system capable of:

Predicting user behaviour using machine learning

Reducing application startup latency

Optimizing CPU and memory usage

Providing energy-efficient operation through Green Mode

Allowing user-controlled scheduling of prediction activities

Synchronizing learned behavioural models across devices

The architecture ensures separation of concerns between user interface, business logic, machine learning, and data management components.


## Conceptual Architecture Diagram


Figure 31 Conceptual Architecture Diagram


### Technologies and Services


Table 31.1 Technologies, Components, and Security Mechanisms Used in the System Architecture

Component

Description

Technology Used

Security Mechanism

Frontend Application

User-facing desktop interface

Flutter

Input Validation, Secure Session Handling

Backend Services

Business logic and system operations

C# / .NET

Access Control, Exception Handling

Local Database

Stores schedules, logs, and system data

SQLite

Local Data Encryption

Machine Learning Engine

Performs prediction and inference

TensorFlow Lite

Secure Model Loading

Cloud Synchronization

Synchronizes model and preferences

Firebase

SSL/TLS Encryption

Dashboard Module

Displays analytics and system metrics

Flutter Widgets

Role-based Access

Prediction Scheduler

Manages user-defined prediction schedules

C# Services + SQLite

Time Validation

Green Mode Manager

Controls energy-saving operations

C# Background Service

Resource Safety Checks


# Architecture Style / Pattern


The Z.A.R.I. system follows a Layered Architecture Pattern integrated with a Cloud-Synchronized Backend-as-a-Service (BaaS) model.


### Reasons for a Layered Architecture Diagram


The layered architecture was selected because it provides:

Clear separation between UI, business logic, and data layers

Easier maintenance and scalability

Improved modularity and code organization

Simplified testing and debugging

Better integration of machine learning services

The Backend-as-a-Service (BaaS) model allows the local frontend application to communicate efficiently with on-device background services and cloud synchronization components.

Figure 3.31 ZARI System Architecture Diagram


# Design Models


The Z.A.R.I. project follows the Object-Oriented Development Approach. The following design models are used to represent system workflows and interactions.


### Activity Diagram



### Permission Wizard


This diagram shows the user login/registration process and permission setup. The app requests important permissions and initializes the database before opening the dashboard.

Figure 3.41 Activity Diagram for Granting Permissions and Log-inFigure 3.41 Activity Diagram for Granting Permissions and Log-in

Figure 3.41 Activity Diagram for Granting Permissions and Log-in

Figure 3.41 Activity Diagram for Granting Permissions and Log-in


### Dashboard and User Preference Management


This diagram explains how users view dashboard statistics and manage app preferences. Changes are stored and updated in the SQLite database

Figure 3.42 Activity Diagram for Dashboard & User Preference Management


### Context Awareness Data Collection


This diagram shows how system APIs collect contextual data like network location, active network state, and timestamps. The data is stored and sent to the inference engine

Figure 3.43 Activity Diagram for Context Awareness Data CollectionFigure 3.43 Activity Diagram for Context Awareness Data Collection

Figure 3.43 Activity Diagram for Context Awareness Data Collection

Figure 3.43 Activity Diagram for Context Awareness Data Collection


### Cloud Ecosystem Sync Routine


This diagram describes how the system securely syncs local data with cloud storage when battery and Wi-Fi conditions are suitable

Figure 3.44 Activity Diagram for Cloud Ecosystem Sync Routine


### Resource Safety and RAM Cleanup


This diagram explains how the system checks battery, temperature, and RAM usage before cleaning inactive processes.

Figure 3.45 Activity Diagram for Resource Safety and RAM Cleanup


### ZARI Action Engine Intelligent Pre-loading


This diagram shows how predicted apps are preloaded in the background for faster launching while respecting blacklist rules

Figure 3.46 Activity Diagram for ZARI Action Engine Intelligent Pre-loading


### Feature Engineering and Inference


This diagram explains how contextual data is processed by the Random Forest model to predict the next app usage

Figure 3.47 Activity Diagram for Feature Engineering and Inference


### Green Mode and Prediction Scheduling


This diagram shows how the scheduler controls prediction tasks while optimizing battery and resource usage.

Figure 3.48 Activity Diagram for Green Mode and Prediction Scheduling


### Class Diagram



### Class Models


Figure 3.49 Class Models


### Class Frontend Flutter


Figure 3.410 Class Frontend Flutter


### Class Flutter Components


Figure 3.411 Class Flutter Components


### Class Backend


Figure 3.412 Class Backend C# .Net


### Classes Relationships


Figure 3.413 Classes Relations


### Sequence Diagram



### Predictive Pre Load


Figure 3.414 Sequence Diagram for Predictive Pre-load


### Authentication and Initial Setup


Figure 3.415 Sequence Diagram for User Authentication & Initial Setup


### Cloud Synchronization


Figure 3.416 Sequence Diagram for Cloud Synchronization and Merge Logic


### Emergency Resource Safety Halt


Figure 3.417 Sequence Diagram for Safety Halt


### Green Mode


Figure 3.418 Sequence Diagram for Green Mode


### Gaming Mode and Notification Snooze


Figure 3.419 Sequence Diagram for Gaming Mode and Notification Snooze


### State Transitions Diagram



### System Operational State


This diagram shows how the Z.A.R.I. system moves between monitoring, inference, green mode, and safety states based on battery, temperature, and user activity

Figure 3.420 State Transition Diagram for System Operational System


### Application Process Lifecycle


This diagram explains how an application changes from not running to pre-loaded, active, and terminated states during usage

Figure 3.421 State Transition Diagram for Application


### Machine Learning Lifecycle


This diagram shows how the machine learning model is trained, synchronized with Firebase, and updated using new user data.

Figure 3.422 State Transition Diagram of Machine Learning Lifecycle


# Data Design


Note: While the logical data dictionaries below represent application-level data types (such as Boolean and Date/Time) for clarity, the physical implementation maps these to native SQLite storage classes. Booleans are stored as INTEGER (0 or 1), and Date/Time values are stored as ISO8601 formatted TEXT strings or UNIX timestamp INTEGERS


### User Activity Logs


Table 3.51 Data Dictionary for User Activity Logs

Type Member

Data Type

Function

LogID

Integer

Unique identifier for each activity log.

Timestamp

DateTime

Stores the exact date and time of the activity.

ActiveApplication

String

Name of the currently active application.

SystemState

String

Current state of the system during activity logging.

CPUUsage

Float

CPU usage percentage at the time of logging.

MemoryUsage

Float

RAM usage percentage during activity.

ContextTrigger

String

Trigger detected by the system (e.g., WiFi, Headphones).


### Prediction Schedules


Table 3.52 Data Dictionary for Prediction Schedules

Type Member

Data Type

Function

ScheduleID

Integer

Unique identifier for the prediction schedule.

DayOfWeek

String

Day selected by the user for scheduling.

StartTime

Time

Time when predictions should stop.

EndTime

Time

Time when predictions should resume.

IsActive

Boolean

Indicates whether the schedule is enabled.

CreatedDate

DateTime

Date when the schedule was created.


### Prediction Results


Table 3.53 Data Dictionary for Prediction Results

Type Member

Data Type

Function

PredictionID

Integer

Unique identifier for prediction results.

PredictedApplication

String

Name of the predicted application.

ConfidenceScore

Float

Confidence percentage generated by the ML model.

PredictionTime

DateTime

Time when prediction was generated.

PredictionStatus

String

Status of prediction execution.

ExecutionResult

String

Indicates whether preload was successful or blocked.


### Green Mode Settings


Table 3.54 Data Dictionary for Green Mode Settings

Type Member

Data Type

Function

SettingID

Integer

Unique identifier for Green Mode settings.

IsGreenModeEnabled

Boolean

Indicates whether Green Mode is active.

OptimizationLevel

String

Stores the selected energy optimization level.

LastUpdated

DateTime

Timestamp of the latest setting update.

AutoEnable

Boolean

Determines if Green Mode activates automatically.


### System Metrics


Table 3.55 Data Dictionary for System Metrics

Type Member

Data Type

Function

MetricID

Integer

Unique identifier for system metric records.

CPUUsage

Float

Current CPU utilization percentage.

RAMUsage

Float

Current RAM utilization percentage.

Temperature

Float

Current device temperature.

BatteryLevel

Float

Current battery percentage of the system.

RecordedTime

DateTime

Time when metrics were recorded.


### User Profiles


Table 3.56 Data Dictionary for User Profiles

Type Member

Data Type

Function

UserID

Integer

Unique identifier for the user.

FullName

String

Full name of the user.

Email

String

User email address.

Password

String

Encrypted password for authentication.

ProfilePicture

String

Path to the user profile image.

CreatedDate

DateTime

Date when the account was created.

LastLogin

DateTime

Last login timestamp of the user.


### Cloud Sync Logs


Table 3.57 Data Dictionary for Cloud Sync Logs

Type Member

Data Type

Function

SyncID

Integer

Unique identifier for synchronization records.

SyncType

String

Type of synchronization performed.

SyncStatus

String

Indicates whether sync succeeded or failed.

SyncTime

DateTime

Time when synchronization occurred.

DeviceName

String

Name of the synchronized device.

ConflictStatus

String

Indicates whether conflicts occurred during sync.


### Pinned Applications


Table 3.58 Data Dictionary for Pinned Applications

Type Member

Data Type

Function

PinID

Integer

Unique identifier for pinned applications.

ApplicationName

String

Name of the pinned application.

PriorityLevel

Integer

Priority level assigned by the user.

IsPinned

Boolean

Indicates whether the app is pinned in memory.

AddedDate

DateTime

Date when the application was pinned.


### Blacklisted Applications


Table 3.59 Data Dictionary of Blacklisted Applications

Type Member

Data Type

Function

BlacklistID

Integer

Unique identifier for blacklist entries.

ApplicationName

String

Name of the blacklisted application.

Reason

String

Reason for blacklisting the application.

AddedDate

DateTime

Date when the application was blacklisted.


### ML Model Storage


Table 3.510 Data Dictionary of ML Model Storage

Type Member

Data Type

Function

ModelID

Integer

Unique identifier for the ML model.

ModelName

String

Name of the machine learning model.

ModelVersion

String

Version of the ML model.

ModelPath

String

Local storage path of the model file.

LastTrained

DateTime

Date when the model was last trained.

Accuracy

Float

Current prediction accuracy of the model.

# EXTRACTED TABLES


[TABLE]
Application Name | Weakness | Proposed Project Solution
Standard Desktop OS Manager | Reactive resource allocation; CPU and RAM are allocated only after an application is launched, resulting in cold-start delays | Pre-Action Engine  predicts user behavior using machine learning and proactively pre-launches or warms applications before interaction
Generic System Optimizers | Context blindness; rely on static heuristics such as closing high-memory processes without understanding user routines | Context Awareness Service  records contextual triggers and usage patterns to adapt optimization decisions to individual workflows
Local Performance Monitoring Tools | Data silos; usage history and learned behavior are lost when the user switches devices or reinstalls the system | Roaming Brain Architecture  encrypts and synchronizes behavioral models to the cloud, enabling continuity across multiple devices
[/TABLE]


[TABLE]
Tools And Technologies | Tool/Technology | Purpose | Rationale
 | Machine Learning | Intelligence Layer | Analyzes user application usage patterns and predicts the probability of the next app launch with high accuracy.
 | TensorFlow Lite  (. tflite ) | Model Storage | Lightweight on-device model format enabling fast predictions with minimal CPU and memory overhead.
 | C# (.NET) | Backend | Handles system interaction, process monitoring, and implementation of predictive optimization logic.
 | Flutter (Dart) | Frontend | Provides a modern, cross-platform dashboard for visualizing predictions, analytics, and system status.
 | Cloud Sync Service | Cloud Repository | Enables secure synchronization of behavioral models and user profiles across devices (“Roaming Brain”).
 | SQLite | Data Persistence Layer | Stores behavioral logs and historical usage data locally for fast retrieval and offline learning.
 | Background Service | Application Logic Layer | Continuously monitors system activity and triggers prediction-based optimization actions.
 | System Monitoring APIs | Resource Monitoring | Provides access to CPU, RAM, and process statistics required for performance analysis.
[/TABLE]


[TABLE]
User class | Description
General User | A General User is an individual who uses a desktop or laptop system for everyday tasks such as browsing, studying, and media usage. These users are the primary users of the Z.A.R.I. system. There are potentially hundreds of users, with most expected to interact with the system daily. General Users typically have basic computer knowledge and expect automatic system optimization without manual configuration.
Power User / Developer | A Power User or Developer is a technically skilled individual who uses resource-intensive applications such as IDEs, compilers, and design tools. These users frequently multitask and require high system efficiency. They are expected to use the system multiple times daily and benefit from predictive app launching and performance optimization.
Gamer | A Gamer is a user who runs high-performance games on their system and requires smooth and uninterrupted performance. Gamers are sensitive to system lag, delays, and background interruptions. The Z.A.R.I. system assists them by preloading frequently used applications and optimizing system resources for better performance.
System Administrator | A System Administrator is an advanced user responsible for managing and monitoring system performance. They may configure system settings, monitor logs, and analyze performance metrics. These users have strong technical expertise and require detailed insights into system behavior and resource usage.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Email Authentication | FR1.1: The system shall allow users to register and log in using  an email  address and password. | Passwords must meet minimum security complexity; emails must follow standard formats.
Password Recovery | FR1.3: The system shall allow users to recover their password or active session. | Recovery links or OTPs must expire after a set time limit (e.g., 15 minutes).
Permissions Wizard | FR1.4:  The system shall present a wizard to guide the user in granting system monitoring permissions and adjusting "Windows Power Plan" settings to prevent the background engine from being suspended . | The application cannot activate its core background inference engine until these mandatory permissions are granted.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
System Metrics Display | FR2.1: The system shall display aggregated metrics including "Total Time Saved," "Model Accuracy," and "RAM Managed." | Metrics must be updated in real-time or upon every dashboard load.
Performance Charts | FR2.2: The system shall render dynamic charts visualizing historical performance data. | Data must reflect accurate local database logs and scale dynamically based on the time axis.
App Pinning | FR2.3: The system shall allow users to manually "Pin" specific applications to keep them active in RAM. | Pinned apps bypass the Intelligent RAM Manager and must never be terminated as "Zombie Processes."
App Blacklisting | FR2.4: The system shall allow users to add applications to a "Blacklist" to prevent them from being pre-loaded. | Blacklisted apps must be completely ignored by the Inference Engine regardless of user habits.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
System Triggers Control | FR3.1: The system shall provide toggle switches to enable/disable specific event listeners (System Boot, Screen Unlock, Headphone Jack). | Disabled triggers must completely halt listening services for that specific event to save battery.
Context Display | FR3.2:  The system shall display the current environmental context, including active network state (Wi-Fi) and network-based location status . | Location status must rely on the Windows Location Service API and user-granted privacy settings .
Live Data Logging | FR3.3: The system shall display a live, read-only terminal of observed context data logs with timestamps. | Displayed logs must accurately reflect rows being inserted into the local SQLite database.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Model Upload/Download | FR4.1: The system shall allow the user to manually upload or download their trained Random Forest Model to/from Firebase. | Manual cloud transfers should verify active internet connectivity before initiating to prevent data corruption.
Profile Backup | FR4.2: The system shall allow the user to push an encrypted backup of their Profile Configuration to the cloud. | Profile data must be encrypted locally before transmission to Firebase.
Sync Status Display | FR4.3: The system shall display the timestamp and status of the last successful Remote Model synchronization. | The status must accurately reflect the server-side confirmation receipt.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
RAM Scanner | FR5.1: The system shall allow the user to trigger a manual RAM usage scan via a "Scan Now" button and view a color-coded capacity bar. | The scan must accurately read available device memory utilizing native Windows system APIs .
Zombie Process Termination | FR5.2: The system shall list detected background processes and provide a "Terminate" action to free up blocked RAM. | System-critical OS services and user "Pinned" apps must be excluded from the Zombie Process list.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Battery Threshold Monitor | FR6.1: The system shall visually display the current battery percentage and indicate if it breaches the 20% safety threshold. | If battery drops below 20%, all automated pre-loading must be instantly blocked.
Temperature Threshold Monitor | FR6.2: The system shall visually display device temperature and indicate if it breaches the 40°C optimal threshold. | If temperature exceeds 40°C, the engine must enter a cooldown state and suspend operations.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Pipeline Tracker | FR7.1: The system shall display the real-time status of the Action Engine Pipeline (Prediction  → Pre-load   →  Launch). | The pipeline UI must update states concurrently with the background service execution.
Gaming Mode Toggles | FR7.2: The system shall provide user toggles to automatically "Snooze Notifications" and "Lock Screen Brightness" upon detecting a gaming launch. | These overrides require explicit "Do Not Disturb" and "System Settings" write permissions from the OS.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Database Optimization | FR8.1: The system shall display SQLite stats (Rows, Size) and provide an "Optimize SQLite" button to clean up old logs. | Optimization must safely truncate outdated rows without deleting the most recent rolling behavioral data.
Model Merging | FR8.2: The system shall display local and cloud backup versions and allow the user to manually "Execute Merge Logic." | Merge logic must gracefully handle weight conflicts between the local v(n) and cloud v(n-1) models.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Feature Engineering Visualizer | FR9.1: The system shall display a read-only visual representation of raw JSON context data being transformed into numeric input vectors. | Vectors must precisely match the input layer dimensions required by the Random Forest algorithm.
Manual Algorithm Execution | FR9.2: The system shall display the highest-confidence prediction and provide a "Run Local Algorithm" button to manually force an inference cycle. | The prediction output must exceed the defined confidence threshold (e.g., >80%) to trigger an automatic pre-load in production.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Green Mode Toggle | FR10.1: The system shall provide a Green Mode toggle to enable or disable low-resource optimization mode. | Green Mode must persist locally and remain active after application  restart  until manually changed by the user.
Dynamic Prediction Polling | FR10.2: The system shall automatically adjust AI prediction polling intervals based on the selected operating mode. | In Normal Mode, predictions shall execute every 3 seconds; in Green Mode, predictions shall execute every 15 seconds to reduce CPU usage.
Background Optimization Control | FR10.3: The system shall reduce background scanning, animation activity, and application preloading when Green Mode is enabled. | Resource-saving actions must not terminate critical monitoring or safety services.
System Metrics Monitoring | FR10.4: The system shall display real-time system metrics including RAM usage percentage and RAM consumption values. | Metrics displayed to the user must refresh periodically and reflect the latest monitored system state.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
Prediction Scheduler | FR11.1: The system shall allow users to create scheduled blocked time windows for AI prediction execution. | Users must select at least one day and define a valid start and end time before saving a schedule.
Scheduled Block Management | FR11.2: The system shall display all configured prediction schedule blocks in a centralized schedule list. | Each schedule entry must support enable/disable controls without deleting the saved rule.
Schedule Rule Activation | FR11.3: The system shall automatically pause AI prediction and app preloading during active blocked schedule periods. | Safety monitoring services must remain active even when prediction scheduling blocks are enabled.
AI Scheduler Status Indicator | FR11.4: The system shall display the current AI scheduler status using a visual activity indicator. | The indicator must show “AI Active” only when prediction services are operational and not blocked by schedules.
Schedule Persistence | FR11.5: The system shall store user-created scheduling rules locally for reuse across application sessions. | Stored schedules must automatically reload when the application restarts.
[/TABLE]


[TABLE]
Event Name | Desktop Trigger (Windows Example) | Desktop Trigger (macOS Example)
System Boot | Task Scheduler (At Startup) | launchd  ( LaunchAgent )
Screen Unlocked | WM_WTSSESSION_CHANGE | com.apple .screenIsUnlocked
Headphones Plugged | IMMNotificationClient  (Audio Endpoint) | Core Audio HAL notification
[/TABLE]


[TABLE]
Event | Functional Requirement (FR-ID: Statement) | Business Rule
System Boot Completed | FR3.1: The application shall initialize as a System Service or Daemon upon OS startup. | The application must be registered in the Windows Registry (HKLM) or macOS  launchd  and run with elevated system privileges if hardware access is required.
User Session Unlock | FR3.2: The system shall detect when the user session transitions from "Locked" to "Active" and trigger the Inference Engine. | The system must distinguish between a full Reboot and a Session Resume. Logging must occur via local file system or local DB (e.g., SQLite) within 500ms.
Audio Peripheral Change | FR3.3: The system shall detect changes in the default audio output device (e.g., USB/3.5mm Jack/Bluetooth). | The application must monitor the OS Audio Endpoint API (e.g., Core Audio or WASAPI) and respond only to "Active" status changes to avoid duplicate logging.
[/TABLE]


[TABLE]
Event Name | Trigger | Source | System State (Before) | Response | System State (After) | Exception Handling
Low Battery Warning | Battery level < 20% (Laptop) or UPS Active (Desktop) | ACPI / Win32_Battery | Normal (Plugged/High Perf) | 1. Suspend Inference Engine. 2. Toggle OS "Power Saver" mode via API. 3. Pause background telemetry. | Eco Mode | If "High Performance" is forced by user, ignore trigger but log "Efficiency Risk."
High Temperature Alert | CPU/GPU Temp >  40 °C | WMI /  ThermalZone  (Desktop) | Peak Load / Overclocked | 1. Kill resource-heavy background pre-loads. 2. Signal OS to engage thermal throttling. 3. Notify User: "ZARI scaling back for cooling." | Thermal Throttling | If temp exceeds 95°C, initiate emergency state save and prepare for forced shutdown.
[/TABLE]


[TABLE]
Event | Functional Requirement (FR-ID: Statement) | Business Rule
Low Battery Warning | FR6.1: The system shall suspend all background machine learning inferences when battery is below 20%. | Core device functions always take priority over predictive pre-loading.
High Temperature Alert | FR6.2: The system shall terminate all artificially suspended processes if device temperature exceeds 40°C. | Hardware safety limits cannot be bypassed by the user.
[/TABLE]


[TABLE]
Event Name | Trigger | Source | System State (Before) | Response | System State (After) | Exception Handling
Prediction Threshold Met | Confidence score > 80% | Module 9: Inference Engine | App fully closed | 1. Request RAM check 2. Execute pre-load command 3. Suspend process in background | App  Pre-loaded | If RAM check fails, abort pre-load command.
Target Game Launched | App state = Foreground | Device OS | App  Pre-loaded | 1. Resume process 2. Snooze notifications 3. Lock screen brightness | Gaming Mode Active | Revert settings if the user manually changes brightness while in-game.
[/TABLE]


[TABLE]
Event | Functional Requirement (FR-ID: Statement) | Business Rule
Low Battery Warning | FR6.1: The system shall suspend all non-critical background inferences and telemetry when the device enters "Battery Saver" mode or falls below 20% capacity. | Power conservation for user-facing tasks (e.g., open apps) takes precedence over the predictive Inference Engine.
High Temperature Alert | FR6.2: The system shall throttle CPU/GPU usage or hibernate the Inference Engine if the hardware temperature exceeds 85°C. | The system must comply with thermal throttling standards to prevent hardware degradation; this state is non-negotiable by the UI.
[/TABLE]


[TABLE]
Feature (derived from UI) | Functional Requirement (FR-ID: Statement) | Business Rule
User Authentication | FR1.1: The system shall authenticate users via OS-level SSO (Single Sign-On) or localized secure credentials. | Access is restricted to the current active OS user session to ensure data privacy.
Dashboard Display | FR2.1: The system shall display a real-time status dashboard showing the Inference Engine's current confidence levels. | Dashboard must refresh UI state within 200ms of any underlying system state change.
Process Monitoring | FR3.1: The system shall hook into the OS Process Manager to track "Top-Level" window activity and duration. | Monitoring excludes background system processes and focuses only on interactive user software.
Inference Engine | FR4.1: The system shall compute the probability of the next application launch using a local ML model. | Predictions must be recalculated every time a new process gains focus (Window Focus Change).
Background Preloading | FR5.1: The system shall utilize "Standby" or "Suspended" RAM states to pre-stage predicted application binaries. | Total preloaded memory footprint must not exceed 15% of available physical RAM.
Settings Panel | FR6.1: The system shall allow users to set "Quiet Hours" and "Excluded Applications" (e.g., Games). | Excluded apps must never be tracked or preloaded to preserve system performance and privacy.
Performance Analytics | FR7.1: The system shall visualize resource savings (RAM/CPU) gained through efficient preloading. | Data must be stored in a local encrypted database to prevent external tampering.
[/TABLE]


[TABLE]
Component | Description | Technology Used | Security Mechanism
Frontend Application | User-facing desktop interface | Flutter | Input Validation, Secure Session Handling
Backend Services | Business logic and system operations | C# / .NET | Access Control, Exception Handling
Local Database | Stores schedules, logs, and system data | SQLite | Local Data Encryption
Machine Learning Engine | Performs prediction and inference | TensorFlow Lite | Secure Model Loading
Cloud Synchronization | Synchronizes model and preferences | Firebase | SSL/TLS Encryption
Dashboard Module | Displays analytics and system metrics | Flutter Widgets | Role-based Access
Prediction Scheduler | Manages user-defined prediction schedules | C# Services + SQLite | Time Validation
Green Mode Manager | Controls energy-saving operations | C# Background Service | Resource Safety Checks
[/TABLE]


[TABLE]
Type Member | Data Type | Function
LogID | Integer | Unique identifier for each activity log.
Timestamp | DateTime | Stores the exact date and time of the activity.
ActiveApplication | String | Name of the currently active application.
SystemState | String | Current state of the system during activity logging.
CPUUsage | Float | CPU usage percentage at the time of logging.
MemoryUsage | Float | RAM usage percentage during activity.
ContextTrigger | String | Trigger detected by the system (e.g.,  WiFi , Headphones).
[/TABLE]


[TABLE]
Type Member | Data Type | Function
ScheduleID | Integer | Unique identifier for the prediction schedule.
DayOfWeek | String | Day selected by the user for scheduling.
StartTime | Time | Time when predictions should stop.
EndTime | Time | Time when predictions should resume.
IsActive | Boolean | Indicates whether the schedule is enabled.
CreatedDate | DateTime | Date when the schedule was created.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
PredictionID | Integer | Unique identifier for prediction results.
PredictedApplication | String | Name of the predicted application.
ConfidenceScore | Float | Confidence percentage generated by the ML model.
PredictionTime | DateTime | Time when prediction was generated.
PredictionStatus | String | Status of prediction execution.
ExecutionResult | String | Indicates whether preload was successful or blocked.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
SettingID | Integer | Unique identifier for Green Mode settings.
IsGreenModeEnabled | Boolean | Indicates whether Green Mode is active.
OptimizationLevel | String | Stores the selected energy optimization level.
LastUpdated | DateTime | Timestamp of the latest setting update.
AutoEnable | Boolean | Determines if Green Mode activates automatically.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
MetricID | Integer | Unique identifier for system metric records.
CPUUsage | Float | Current CPU utilization percentage.
RAMUsage | Float | Current RAM utilization percentage.
Temperature | Float | Current device temperature.
BatteryLevel | Float | Current battery percentage of the system.
RecordedTime | DateTime | Time when metrics were recorded.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
UserID | Integer | Unique identifier for the user.
FullName | String | Full name of the user.
Email | String | User email address.
Password | String | Encrypted password for authentication.
ProfilePicture | String | Path to the user profile image.
CreatedDate | DateTime | Date when the account was created.
LastLogin | DateTime | Last login timestamp of the user.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
SyncID | Integer | Unique identifier for synchronization records.
SyncType | String | Type of synchronization performed.
SyncStatus | String | Indicates whether sync succeeded or failed.
SyncTime | DateTime | Time when synchronization occurred.
DeviceName | String | Name of the synchronized device.
ConflictStatus | String | Indicates whether conflicts occurred during sync.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
PinID | Integer | Unique identifier for pinned applications.
ApplicationName | String | Name of the pinned application.
PriorityLevel | Integer | Priority level assigned by the user.
IsPinned | Boolean | Indicates whether the app is pinned in memory.
AddedDate | DateTime | Date when the application was pinned.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
BlacklistID | Integer | Unique identifier for blacklist entries.
ApplicationName | String | Name of the blacklisted application.
Reason | String | Reason for blacklisting the application.
AddedDate | DateTime | Date when the application was blacklisted.
[/TABLE]


[TABLE]
Type Member | Data Type | Function
ModelID | Integer | Unique identifier for the ML model.
ModelName | String | Name of the machine learning model.
ModelVersion | String | Version of the ML model.
ModelPath | String | Local storage path of the model file.
LastTrained | DateTime | Date when the model was last trained.
Accuracy | Float | Current prediction accuracy of the model.
[/TABLE]

