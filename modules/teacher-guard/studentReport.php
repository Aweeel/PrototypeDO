<?php 
require_once __DIR__ . '/../../includes/config.php'; 
require_once __DIR__ . '/../../includes/auth_check.php'; 
require_once __DIR__ . '/../../includes/functions.php'; 
$maxImageAttachments = 3;

// Handle AJAX requests 
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['ajax'])) { 
    header('Content-Type: application/json'); 

    if (isset($_POST['action']) && $_POST['action'] === 'markPasswordWarningShown') { 
        $_SESSION['password_warning_modal_shown'] = true; 
        echo json_encode(['success' => true, 'message' => 'Password warning marked as shown']); 
        exit; 
    } 

    if ($_POST['action'] === 'lookupStudent') { 
        $studentNumber = $_POST['studentNumber'] ?? ''; 

        if (empty($studentNumber)) { 
            echo json_encode(['success' => false, 'error' => 'Student number required']); 
            exit; 
        } 

        $student = getStudentById($studentNumber); 

        if ($student) { 
            echo json_encode([ 
                'success' => true, 
                'student' => [ 
                    'student_id' => $student['student_id'], 
                    'first_name' => $student['first_name'], 
                    'last_name' => $student['last_name'], 
                    'full_name' => $student['first_name'] . ' ' . $student['last_name'], 
                    'grade_year' => $student['grade_year'] ?? 'N/A', 
                    'track_course' => $student['track_course'] ?? 'N/A' 
                ] 
            ]); 
        } else { 
            echo json_encode(['success' => false, 'error' => 'Student not found']); 
        } 
        exit; 
    } 

    if ($_POST['action'] === 'submitReport') { 
        $uploadedImageNames = $_FILES['images']['name'] ?? [];
        $uploadedImageCount = is_array($uploadedImageNames)
            ? count(array_filter($uploadedImageNames, static fn($name) => is_string($name) && $name !== ''))
            : 0;
        if ($uploadedImageCount > $maxImageAttachments) {
            echo json_encode(['success' => false, 'error' => "You can attach up to {$maxImageAttachments} images."]);
            exit;
        }

        $data = [ 
            'student_number' => $_POST['studentNumber'], 
            'student_name' => $_POST['studentName'], 
            'case_type' => $_POST['caseType'], 
            'severity' => $_POST['severity'] ?? 'Minor', // Default to Minor if not specified 
            'status' => 'Pending', 
            'assigned_to' => null, // Will be assigned by DO 
            'reported_by' => $_SESSION['user_id'] ?? null, 
            'description' => $_POST['description'], 
            'notes' => $_POST['notes'] ?? '' 
        ]; 

        try { 
            $newCaseId = createCase($data); 

            // Check if duplicate violation was detected 
            if ($newCaseId === false) { 
                echo json_encode(['success' => false, 'error' => 'A violation of this type has already been recorded for this student today']); 
                exit; 
            } 

            // Audit log the report submission 
            auditReportSubmitted($newCaseId, $data['student_name'], $data['case_type'], $data['severity']); 

            updateStudentOffenseCount($data['student_number']); 

            error_log("studentReport: New case created - $newCaseId for student {$data['student_number']}"); 

            // Handle image attachments 
            if (isset($_FILES['images']) && !empty($_FILES['images']['name'][0])) { 
                $attachmentPaths = []; 
                $imageCount = count($_FILES['images']['name']); 

                for ($i = 0; $i < $imageCount; $i++) { 
                    $file = [ 
                        'name' => $_FILES['images']['name'][$i], 
                        'type' => $_FILES['images']['type'][$i], 
                        'tmp_name' => $_FILES['images']['tmp_name'][$i], 
                        'error' => $_FILES['images']['error'][$i], 
                        'size' => $_FILES['images']['size'][$i] 
                    ]; 

                    $attachmentPath = saveAttachmentForCase($newCaseId, $file); 
                    if ($attachmentPath) { 
                        $attachmentPaths[] = $attachmentPath; 
                        error_log("studentReport: Image attachment saved - $attachmentPath"); 
                    } else { 
                        error_log("studentReport: Failed to save image attachment - {$file['name']}"); 
                    } 
                } 

                // Add attachments to case if any were saved 
                if (!empty($attachmentPaths)) { 
                    addCaseAttachments($newCaseId, $attachmentPaths); 
                    error_log("studentReport: Added " . count($attachmentPaths) . " attachments to case"); 
                } 
            } 

            // Notify DO users of the new report 
            notifyDOOnNewReport( 
                $newCaseId, 
                $data['student_name'], 
                $data['case_type'], 
                $data['severity'] 
            ); 

            // Notify the student that they have been reported 
            $notificationSent = notifyStudentOnNewCase( 
                $data['student_number'], 
                $newCaseId, 
                $data['case_type'], 
                $data['severity'] 
            ); 

            if ($notificationSent) { 
                error_log("studentReport: Student notification sent successfully"); 
            } else { 
                error_log("studentReport: Student notification failed or student has no user_id"); 
            } 

            echo json_encode([ 
                'success' => true,  
                'caseId' => $newCaseId,  
                'message' => 'Report submitted successfully' 
            ]); 
        } catch (Exception $e) { 
            error_log("studentReport: Exception - " . $e->getMessage()); 
            echo json_encode(['success' => false, 'error' => $e->getMessage()]); 
        } 
        exit; 
    } 
} 

$pageTitle = "Report Student Incident"; 
$adminName = getFormattedUserName(); 

// Fetch the ten most common active minor case types and their descriptions.
$sql = "SELECT ot.offense_name AS case_type, ot.category AS severity, ot.description,
           COUNT(c.case_id) AS usage_count
    FROM offense_types ot
    LEFT JOIN cases c
        ON c.case_type = ot.offense_name
        AND c.severity = 'Minor'
        AND c.is_archived = 0
    WHERE ot.is_active = 1
      AND ot.category = 'Minor'
      AND ot.offense_name <> 'Others'
    GROUP BY ot.offense_id, ot.offense_name, ot.category, ot.description
    ORDER BY usage_count DESC, ot.offense_name
    LIMIT 10";
$topCaseTypes = fetchAll($sql); 
$caseTypesList = array_column($topCaseTypes, 'case_type'); 
$caseTypeSeverityMap = array_combine( 
    array_column($topCaseTypes, 'case_type'), 
    array_column($topCaseTypes, 'severity') 
); 
$caseTypeDescriptionMap = array_combine( 
    array_column($topCaseTypes, 'case_type'), 
    array_column($topCaseTypes, 'description') 
); 
?> 

<!DOCTYPE html> 
<html lang="en"> 
<head> 
    <meta charset="UTF-8"> 
    <meta name="viewport" content="width=device-width, initial-scale=1.0"> 
    <title>STI Discipline Office - <?php echo htmlspecialchars($pageTitle); ?></title> 
    <script>(function(){if(localStorage.getItem('theme')==='dark'){document.documentElement.classList.add('dark');}})();</script>
    <script src="https://cdn.tailwindcss.com"></script>
    <script> 
        tailwind.config = { darkMode: 'class' }; 
        if (localStorage.getItem("theme") === "dark") { 
            document.documentElement.classList.add("dark"); 
        } 
        function toggleDarkMode() { 
            const html = document.documentElement; 
            const isDark = html.classList.toggle("dark"); 
            localStorage.setItem("theme", isDark ? "dark" : "light"); 
        } 
    </script> 
    <style>
        :root {
            color-scheme: light;
        }

        :root.dark,
        html.dark {
            color-scheme: dark;
        }

        #reportForm input,
        #reportForm select,
        #reportForm textarea {
            -webkit-appearance: none;
            appearance: none;
            box-sizing: border-box;
            max-width: 100%;
            min-width: 0;
        }

        #reportForm input:not([type="hidden"]),
        #reportForm select,
        #reportForm textarea {
            color-scheme: light;
            -webkit-text-fill-color: #111827;
        }

        #reportForm input:not([type="hidden"])::placeholder,
        #reportForm textarea::placeholder,
        #reportForm input:not([type="hidden"])::-webkit-input-placeholder,
        #reportForm textarea::-webkit-input-placeholder,
        #reportForm input:not([type="hidden"])::-moz-placeholder,
        #reportForm textarea::-moz-placeholder {
            color: #9ca3af !important;
            opacity: 1 !important;
            -webkit-text-fill-color: #9ca3af !important;
        }

        .dark #reportForm input:not([type="hidden"]),
        .dark #reportForm select,
        .dark #reportForm textarea {
            color-scheme: dark;
            -webkit-text-fill-color: #f3f4f6;
        }

        .dark #reportForm input:not([type="hidden"])::placeholder,
        .dark #reportForm textarea::placeholder,
        .dark #reportForm input:not([type="hidden"])::-webkit-input-placeholder,
        .dark #reportForm textarea::-webkit-input-placeholder,
        .dark #reportForm input:not([type="hidden"])::-moz-placeholder,
        .dark #reportForm textarea::-moz-placeholder {
            color: #94a3b8 !important;
            opacity: 1 !important;
            -webkit-text-fill-color: #94a3b8 !important;
        }

        #reportForm select:invalid {
            color: #9ca3af !important;
            -webkit-text-fill-color: #9ca3af !important;
        }

        #reportForm select:invalid option:not([value=""]) {
            color: #111827;
        }

        .dark #reportForm select:invalid {
            color: #94a3b8 !important;
            -webkit-text-fill-color: #94a3b8 !important;
        }

        .dark #reportForm select:invalid option:not([value=""]) {
            color: #f3f4f6;
        }

        #reportForm select[data-placeholder="true"] {
            color: #9ca3af !important;
            -webkit-text-fill-color: #9ca3af !important;
        }

        #reportForm select[data-placeholder="true"] option[value=""] {
            color: #9ca3af;
        }

        .dark #reportForm select[data-placeholder="true"] {
            color: #94a3b8 !important;
            -webkit-text-fill-color: #94a3b8 !important;
        }

        .dark #reportForm select[data-placeholder="true"] option[value=""] {
            color: #94a3b8;
        }

        #reportForm input:disabled,
        #reportForm textarea:disabled {
            -webkit-text-fill-color: #4b5563;
            opacity: 1;
        }

        .dark #reportForm input:disabled,
        .dark #reportForm textarea:disabled {
            -webkit-text-fill-color: #e2e8f0;
        }

        @media (max-width: 639px) {
            #reportForm input:not([type="hidden"]),
            #reportForm select,
            #reportForm textarea {
                min-height: 3rem;
                font-size: 1rem;
                max-width: 100%;
                box-sizing: border-box;
                -webkit-appearance: none;
                background-color: #fff;
                color: #111827;
                -webkit-text-fill-color: #111827;
            }

            #reportForm textarea {
                min-height: 6rem;
            }

            .dark #reportForm input:not([type="hidden"]),
            .dark #reportForm select,
            .dark #reportForm textarea {
                background-color: #1e293b;
                color: #f3f4f6;
                -webkit-text-fill-color: #f3f4f6;
            }
        }

        #reportForm input:placeholder-shown,
        #reportForm textarea:placeholder-shown {
            color: #9ca3af !important;
            -webkit-text-fill-color: #9ca3af !important;
            opacity: 1;
        }

        .dark #reportForm input:placeholder-shown,
        .dark #reportForm textarea:placeholder-shown {
            color: #94a3b8 !important;
            -webkit-text-fill-color: #94a3b8 !important;
            opacity: 1;
        }

        #reportForm input:placeholder-shown::placeholder,
        #reportForm textarea:placeholder-shown::placeholder,
        #reportForm input:placeholder-shown::-webkit-input-placeholder,
        #reportForm textarea:placeholder-shown::-webkit-input-placeholder {
            color: #9ca3af !important;
            -webkit-text-fill-color: #9ca3af !important;
            opacity: 1 !important;
        }

        .dark #reportForm input:placeholder-shown::placeholder,
        .dark #reportForm textarea:placeholder-shown::placeholder,
        .dark #reportForm input:placeholder-shown::-webkit-input-placeholder,
        .dark #reportForm textarea:placeholder-shown::-webkit-input-placeholder {
            color: #94a3b8 !important;
            -webkit-text-fill-color: #94a3b8 !important;
            opacity: 1 !important;
        }

        /* Keep native input/option rendering reliable in Safari on Apple devices. */
        @supports (-webkit-touch-callout: none) {
            #reportForm select {
                -webkit-appearance: none;
                appearance: none;
            }

            #reportForm input:not([type="hidden"]),
            #reportForm textarea {
                -webkit-text-fill-color: #111827;
            }

            #reportForm input:not([type="hidden"])::placeholder,
            #reportForm textarea::placeholder,
            #reportForm input:not([type="hidden"])::-webkit-input-placeholder,
            #reportForm textarea::-webkit-input-placeholder {
                -webkit-text-fill-color: #9ca3af;
            }

            .dark #reportForm input:not([type="hidden"]),
            .dark #reportForm textarea {
                -webkit-text-fill-color: #f3f4f6;
            }

            .dark #reportForm input:not([type="hidden"])::placeholder,
            .dark #reportForm textarea::placeholder,
            .dark #reportForm input:not([type="hidden"])::-webkit-input-placeholder,
            .dark #reportForm textarea::-webkit-input-placeholder {
                -webkit-text-fill-color: #94a3b8;
            }
        }
    </style>
</head> 

<body class="bg-gray-50 dark:bg-[#1F2937] text-gray-900 dark:text-gray-100 transition-colors duration-300 antialiased [scrollbar-gutter:stable]"> 

    <?php include __DIR__ . '/../../includes/sidebar.php'; ?> 

    <div class="flex h-screen overflow-hidden"> 
        <div class="flex-1 overflow-y-auto ml-0 md:ml-64 transition-all duration-300"> 
            
            <?php include __DIR__ . '/../../includes/header.php'; ?> 

            <main class="p-4 pt-20 md:p-8 md:pt-28 min-h-screen transition-colors duration-300"> 
                <!-- Page Title --> 
                <div class="mb-6"> 
                    <h1 class="text-xl md:text-2xl font-bold text-gray-900 dark:text-gray-100"> 
                        Report Student Incident 
                    </h1> 
                    <p class="text-xs md:text-sm text-gray-600 dark:text-gray-400 mt-1"> 
                        Submit a new incident report for disciplinary review 
                    </p> 
                </div> 

                <!-- Report Form --> 
                <div class="bg-white dark:bg-[#111827] rounded-lg shadow-sm border border-gray-200 dark:border-slate-700"> 
                    <form id="reportForm" class="p-4 md:p-6 space-y-4 md:space-y-6"> 
                        <!-- Student Number Lookup --> 
                        <div> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Student Number <span class="text-red-500">*</span> 
                            </label> 
                            <input type="text"  
                                   id="studentNumber"  
                                   required  
                                   placeholder="e.g., 02000000001" 
                                   class="w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100 focus:ring-2 focus:ring-blue-500 outline-none"> 
                            <p id="studentLookupStatus" class="text-xs mt-1 hidden"></p> 
                        </div> 

                        <!-- Student Name (auto-filled) --> 
                        <div> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Student Name <span class="text-red-500">*</span> 
                            </label> 
                            <input type="text"  
                                   id="studentName"  
                                   required  
                                   readonly 
                                   placeholder="Enter student number first..." 
                                   class="w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-gray-100 dark:bg-slate-600 text-gray-900 dark:text-gray-100 cursor-not-allowed"> 
                        </div> 

                        <!-- Student Info Display --> 
                        <div id="studentInfoDisplay" class="hidden p-4 bg-blue-50 dark:bg-blue-900/20 border border-blue-200 dark:border-blue-800 rounded-lg"> 
                            <div class="grid grid-cols-1 sm:grid-cols-2 gap-3 md:gap-4 text-sm"> 
                                <div> 
                                    <span class="text-gray-600 dark:text-gray-400">Grade/Year:</span> 
                                    <span id="studentGrade" class="ml-2 font-medium text-gray-900 dark:text-gray-100"></span> 
                                </div> 
                                <div> 
                                    <span class="text-gray-600 dark:text-gray-400">Track/Course:</span> 
                                    <span id="studentTrack" class="ml-2 font-medium text-gray-900 dark:text-gray-100"></span> 
                                </div> 
                            </div> 
                        </div> 

                        <!-- Case Type --> 
                        <div> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Case Type <span class="text-red-500">*</span> 
                            </label> 
                            <select id="caseType"  
                                    required  
                                    data-placeholder="true"
                                    onchange="handleCaseTypeChange()" 
                                    class="w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100"> 
                                <option value="" disabled selected>Select case type...</option> 
                                <?php foreach ($caseTypesList as $caseType): ?> 
                                    <option value="<?php echo htmlspecialchars($caseType); ?>"><?php echo htmlspecialchars($caseType); ?></option> 
                                <?php endforeach; ?> 
                                <option value="Other">Other (Specify in description)</option> 
                            </select> 
                        </div> 

                        <!-- Severity (Auto-detected) --> 
                        <div style="display: none;"> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Incident Severity 
                            </label> 
                            <div class="flex items-center gap-2"> 
                                <input type="hidden" id="severity" value=""> 
                                <div class="flex-1 px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-gray-100 dark:bg-slate-600 text-gray-900 dark:text-gray-100"> 
                                    <span id="severityDisplay" class="font-medium">Select a case type...</span> 
                                </div> 
                                <span id="severityBadge" class="px-3 py-2 rounded-lg font-semibold text-sm hidden" style="min-width: 80px; text-align: center;"></span> 
                            </div> 
                        </div> 

                        <!-- Description --> 
                        <div> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Description <span id="descRequired" class="text-red-500" style="display: none;">*</span> 
                            </label> 
                            <textarea id="description"  
                                      rows="4" 
                                      placeholder="Describe the incident in detail..." 
                                      disabled
                                      class="w-full min-h-[82px] rounded-lg border border-dashed border-slate-300 dark:border-slate-600 bg-slate-50 dark:bg-slate-700/60 px-3 py-2 text-sm leading-relaxed text-slate-600 dark:text-slate-300 resize-none disabled:cursor-not-allowed"></textarea> 
                        </div> 

                        <!-- Additional Notes --> 
                        <div> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Additional Notes 
                            </label> 
                            <textarea id="notes"  
                                      rows="3" 
                                      placeholder="Any additional information..." 
                                      class="w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-white dark:bg-slate-700 text-gray-900 dark:text-gray-100 resize-none"></textarea> 
                        </div> 

                        <!-- Image Attachments --> 
                        <div> 
                            <label class="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2"> 
                                Attach Images 
                            </label> 

                            <!-- Drag and Drop Area --> 
                            <div id="uploadDropZone"  
                                 class="relative w-full p-4 md:p-8 border-2 border-dashed border-gray-300 dark:border-slate-600 rounded-lg bg-gray-50 dark:bg-slate-800/50 hover:bg-gray-100 dark:hover:bg-slate-800/70 transition-colors cursor-pointer" 
                                 ondrop="handleDrop(event)" 
                                 ondragover="handleDragOver(event)" 
                                 ondragleave="handleDragLeave(event)"> 

                                <input type="file"  
                                       id="imageAttachments"  
                                       multiple  
                                       accept="image/*" 
                                       capture="environment" 
                                       onchange="handleImageSelect()" 
                                       class="sr-only">

                                <div class="text-center"> 
                                    <svg class="mx-auto h-8 w-8 md:h-12 md:w-12 text-gray-400 dark:text-gray-500 mb-2" stroke="currentColor" fill="none" viewBox="0 0 48 48"> 
                                        <path d="M28 8H12a4 4 0 00-4 4v20a4 4 0 004 4h24a4 4 0 004-4V20" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/> 
                                        <circle cx="21" cy="34" r="8" stroke-width="2"/> 
                                        <path d="M35 12l-8 8m0 0l-8-8m8 8v-8" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/> 
                                    </svg> 
                                    <p class="text-sm font-medium text-gray-700 dark:text-gray-300"> 
                                        <label for="imageAttachments"
                                               class="text-blue-600 dark:text-blue-400 hover:underline cursor-pointer">
                                            Click to upload 
                                        </label>
                                        or drag and drop 
                                    </p> 
                                    <p class="text-xs text-gray-500 dark:text-gray-400 mt-1"> 
                                        Up to 3 images (Max 20MB each)
                                    </p> 
                                </div> 
                            </div> 

                            <!-- Image Preview Container --> 
                            <div id="imagePreviewContainer" class="mt-4 grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-4 hidden"> 
                                <!-- Previews will be added here --> 
                            </div> 
                        </div> 

                        <!-- Action Buttons --> 
                        <div class="flex flex-col-reverse sm:flex-row justify-end gap-3 pt-4 border-t border-gray-200 dark:border-slate-700"> 
                            <button type="button"  
                                    onclick="window.history.back()" 
                                    class="w-full sm:w-auto px-4 py-2 border border-gray-300 dark:border-slate-600 rounded-lg hover:bg-gray-50 dark:hover:bg-slate-700 transition-colors text-center"> 
                                Cancel 
                            </button> 
                            <button type="submit" 
                                    class="w-full sm:w-auto px-6 py-2 bg-green-600 text-white rounded-lg hover:bg-green-700 transition-colors font-medium text-center"> 
                                Submit Report 
                            </button> 
                        </div> 
                    </form> 
                </div> 
            </main> 
        </div> 
    </div> 

    <script> 
        const MAX_IMAGE_ATTACHMENTS = <?= json_encode($maxImageAttachments) ?>;

        // Severity and description mappings from server 
        const caseTypeSeverityMap = <?php echo json_encode($caseTypeSeverityMap); ?>; 
        const caseTypeDescriptionMap = <?php echo json_encode($caseTypeDescriptionMap); ?>; 

        // Notification function
        function showNotification(message, type = 'info') { 
            showNotificationModal(message, type);
        } 

        // Submit Button Event Listeners
        const submitBtn = document.querySelector('button[type="submit"]'); 
        if (submitBtn) { 
            submitBtn.addEventListener('click', function(e) { 
            }); 
        } 

        // Form submission handler 
        const reportForm = document.getElementById('reportForm'); 
        if (reportForm) { 
            reportForm.addEventListener('submit', async (e) => { 
                e.preventDefault(); 
                
                const studentName = document.getElementById('studentName').value; 
                const caseType = document.getElementById('caseType').value; 
                const description = document.getElementById('description').value; 

                // Validation 
                if (!studentName) { 
                    showNotification('Please enter a valid student number', 'error'); 
                    return; 
                } 

                if (!caseType) { 
                    showNotification('Please select a Case Type', 'error'); 
                    return; 
                } 

                if (caseType === 'Other') { 
                    if (!description.trim()) { 
                        showNotification('Description is required when Case Type is "Other"', 'error'); 
                        return; 
                    } 
                } 

                showNotification('Submitting report...', 'info'); 

                const formData = new FormData(); 
                formData.append('ajax', '1'); 
                formData.append('action', 'submitReport'); 
                formData.append('studentNumber', document.getElementById('studentNumber').value); 
                formData.append('studentName', studentName); 
                formData.append('caseType', caseType); 
                formData.append('severity', document.getElementById('severity').value); 
                formData.append('description', description); 
                formData.append('notes', document.getElementById('notes').value); 

                // Add image files 
                const imageFiles = document.getElementById('imageAttachments').files; 
                for (let i = 0; i < imageFiles.length; i++) { 
                    formData.append('images[]', imageFiles[i]); 
                } 

                try { 
                    const response = await fetch(window.location.href, { 
                        method: 'POST', 
                        body: formData 
                    }); 

                    const data = await response.json(); 

                    if (data.success) { 
                        showNotification('Report submitted successfully!', 'success'); 
                        resetReportForm();
                        setTimeout(() => window.history.back(), 1500); 
                    } else { 
                        showNotification('Unable to submit report: ' + (data.error || 'The server did not provide a reason. Check the report details and try again.'), 'error');
                    } 
                } catch (error) { 
                    console.error('Submit error:', error); 
                    showNotification('The report could not be submitted because the server did not return a valid response. Check your connection and try again.', 'error');
                } 
            }); 
        } 

        function resetReportForm() {
            reportForm.reset();
            clearTimeout(lookupTimeout);

            const studentName = document.getElementById('studentName');
            const statusEl = document.getElementById('studentLookupStatus');
            const infoDisplay = document.getElementById('studentInfoDisplay');
            const description = document.getElementById('description');
            const descRequired = document.getElementById('descRequired');
            const severityDisplay = document.getElementById('severityDisplay');
            const severityBadge = document.getElementById('severityBadge');
            const previewContainer = document.getElementById('imagePreviewContainer');

            studentName.readOnly = true;
            studentName.placeholder = 'Enter student number first...';
            studentName.className = 'w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-gray-100 dark:bg-slate-600 text-gray-900 dark:text-gray-100 cursor-not-allowed';

            statusEl.textContent = '';
            statusEl.className = 'text-xs mt-1 hidden';
            infoDisplay.classList.add('hidden');
            description.disabled = true;
            description.required = false;
            descRequired.style.display = 'none';
            severityDisplay.textContent = 'Select a case type...';
            severityBadge.textContent = '';
            severityBadge.classList.add('hidden');
            previewContainer.innerHTML = '';
            previewContainer.classList.add('hidden');
        }

        // Student lookup with debounce 
        let lookupTimeout; 
        document.getElementById('studentNumber').addEventListener('input', (e) => { 
            clearTimeout(lookupTimeout); 
            const studentNumber = e.target.value.trim(); 
            const statusEl = document.getElementById('studentLookupStatus'); 
            const nameInput = document.getElementById('studentName'); 
            const infoDisplay = document.getElementById('studentInfoDisplay'); 

            if (studentNumber.length < 5) { 
                statusEl.classList.add('hidden'); 
                nameInput.value = ''; 
                infoDisplay.classList.add('hidden'); 
                return; 
            } 

            statusEl.textContent = 'Looking up student...'; 
            statusEl.className = 'text-xs mt-1 text-blue-600 dark:text-blue-400'; 
            statusEl.classList.remove('hidden'); 

            lookupTimeout = setTimeout(async () => { 
                try { 
                    const formData = new FormData(); 
                    formData.append('ajax', '1'); 
                    formData.append('action', 'lookupStudent'); 
                    formData.append('studentNumber', studentNumber); 

                    const response = await fetch(window.location.href, { 
                        method: 'POST', 
                        body: formData 
                    }); 

                    const data = await response.json(); 

                    if (data.success) { 
                        nameInput.value = data.student.full_name; 
                        nameInput.readOnly = true; 
                        nameInput.className = 'w-full px-3 py-2 border border-gray-300 dark:border-slate-600 rounded-lg bg-gray-100 dark:bg-slate-600 text-gray-900 dark:text-gray-100 cursor-not-allowed'; 

                        document.getElementById('studentGrade').textContent = data.student.grade_year; 
                        document.getElementById('studentTrack').textContent = data.student.track_course; 
                        infoDisplay.classList.remove('hidden'); 

                        statusEl.textContent = '✓ Student found'; 
                        statusEl.className = 'text-xs mt-1 text-green-600 dark:text-green-400'; 
                    } else { 
                        nameInput.value = ''; 
                        nameInput.readOnly = true; 
                        nameInput.placeholder = 'Student not found in database'; 
                        nameInput.className = 'w-full px-3 py-2 border border-red-300 dark:border-red-600 rounded-lg bg-red-50 dark:bg-red-900/20 text-red-900 dark:text-red-100 cursor-not-allowed'; 
                        infoDisplay.classList.add('hidden'); 

                        statusEl.textContent = '⚠ Student not found. Please check the student number.'; 
                        statusEl.className = 'text-xs mt-1 text-red-600 dark:text-red-400'; 
                    } 
                } catch (error) { 
                    console.error('Lookup error:', error); 
                    statusEl.textContent = '⚠ Error looking up student'; 
                    statusEl.className = 'text-xs mt-1 text-red-600 dark:text-red-400'; 
                } 
            }, 500); 
        }); 

        // Handle case type change 
        function handleCaseTypeChange() { 
            const caseTypeSelect = document.getElementById('caseType');
            const caseType = caseTypeSelect.value;
            caseTypeSelect.dataset.placeholder = caseType === '' ? 'true' : 'false';
            const description = document.getElementById('description'); 
            const descRequired = document.getElementById('descRequired'); 
            const severityInput = document.getElementById('severity'); 
            const severityDisplay = document.getElementById('severityDisplay'); 
            const severityBadge = document.getElementById('severityBadge'); 

            if (caseType === '') { 
                severityInput.value = ''; 
                severityDisplay.textContent = 'Select a case type...'; 
                severityBadge.classList.add('hidden'); 
                description.value = ''; 
                description.disabled = true; 
                description.required = false; 
                descRequired.style.display = 'none'; 
            } else if (caseType === 'Other') { 
                severityInput.value = 'Minor'; 
                severityDisplay.textContent = 'Minor'; 
                severityBadge.textContent = 'Minor'; 
                severityBadge.className = 'px-3 py-2 rounded-lg font-semibold text-sm bg-yellow-100 dark:bg-yellow-900/30 text-yellow-800 dark:text-yellow-300'; 
                severityBadge.classList.remove('hidden'); 
                description.value = ''; 
                description.disabled = false; 
                description.required = true; 
                descRequired.style.display = 'inline'; 
            } else if (caseTypeSeverityMap[caseType]) { 
                const severity = caseTypeSeverityMap[caseType]; 
                severityInput.value = severity; 
                severityDisplay.textContent = severity; 

                if (severity === 'Major') { 
                    severityBadge.textContent = severity; 
                    severityBadge.className = 'px-3 py-2 rounded-lg font-semibold text-sm bg-red-100 dark:bg-red-900/30 text-red-800 dark:text-red-300'; 
                } else { 
                    severityBadge.textContent = severity; 
                    severityBadge.className = 'px-3 py-2 rounded-lg font-semibold text-sm bg-yellow-100 dark:bg-yellow-900/30 text-yellow-800 dark:text-yellow-300'; 
                } 
                severityBadge.classList.remove('hidden'); 

                description.value = caseTypeDescriptionMap[caseType] || ''; 
                description.disabled = true; 

                description.required = false; 
                descRequired.style.display = 'none'; 
            } 
        } 

        // Initialize the select state in case Safari restores a previous form value.
        handleCaseTypeChange();

        // Drag & Drop Handlers
        function handleDragOver(e) { 
            e.preventDefault(); 
            e.stopPropagation(); 
            const dropZone = document.getElementById('uploadDropZone'); 
            dropZone.classList.add('border-blue-400', 'dark:border-blue-500', 'bg-blue-50', 'dark:bg-blue-900/20'); 
            dropZone.classList.remove('border-gray-300', 'dark:border-slate-600', 'bg-gray-50', 'dark:bg-slate-800/50'); 
        } 

        function handleDragLeave(e) { 
            e.preventDefault(); 
            e.stopPropagation(); 
            const dropZone = document.getElementById('uploadDropZone'); 
            dropZone.classList.remove('border-blue-400', 'dark:border-blue-500', 'bg-blue-50', 'dark:bg-blue-900/20'); 
            dropZone.classList.add('border-gray-300', 'dark:border-slate-600', 'bg-gray-50', 'dark:bg-slate-800/50'); 
        } 

        function handleDrop(e) { 
            e.preventDefault(); 
            e.stopPropagation(); 

            const dropZone = document.getElementById('uploadDropZone'); 
            dropZone.classList.remove('border-blue-400', 'dark:border-blue-500', 'bg-blue-50', 'dark:bg-blue-900/20'); 
            dropZone.classList.add('border-gray-300', 'dark:border-slate-600', 'bg-gray-50', 'dark:bg-slate-800/50'); 

            const files = e.dataTransfer.files; 
            document.getElementById('imageAttachments').files = files; 
            handleImageSelect(); 
        } 

        // Image Selection and Previews
        function handleImageSelect() { 
            const fileInput = document.getElementById('imageAttachments'); 
            const previewContainer = document.getElementById('imagePreviewContainer'); 
            let files = Array.from(fileInput.files);

            if (files.length > MAX_IMAGE_ATTACHMENTS) {
                const dataTransfer = new DataTransfer();
                files.slice(0, MAX_IMAGE_ATTACHMENTS).forEach((file) => dataTransfer.items.add(file));
                fileInput.files = dataTransfer.files;
                files = Array.from(fileInput.files);
                showNotification(`You can attach up to ${MAX_IMAGE_ATTACHMENTS} images. Only the first ${MAX_IMAGE_ATTACHMENTS} were kept.`, 'error');
            }

            previewContainer.innerHTML = ''; 

            if (files.length === 0) { 
                previewContainer.classList.add('hidden'); 
                return; 
            } 

            previewContainer.classList.remove('hidden'); 

            files.forEach((file, index) => {
                if (file.size > 20 * 1024 * 1024) {
                    showNotification(`File "${file.name}" exceeds 20MB limit`, 'error');
                    return; 
                } 

                const reader = new FileReader(); 
                reader.onload = (e) => { 
                    const previewDiv = document.createElement('div'); 
                    previewDiv.className = 'relative bg-white dark:bg-slate-700 rounded-lg overflow-hidden shadow-sm border border-gray-200 dark:border-slate-600 hover:shadow-md transition-shadow'; 
                    previewDiv.innerHTML = ` 
                        <div class="relative"> 
                            <img src="${e.target.result}" alt="Preview" class="w-full h-40 object-cover"> 
                            <button type="button" class="absolute top-2 right-2 bg-red-500 hover:bg-red-600 text-white rounded-full w-8 h-8 flex items-center justify-center text-lg leading-none transition-colors shadow-md" onclick="removeImage(${index})" title="Remove image">×</button> 
                        </div> 
                        <div class="p-3 bg-gray-50 dark:bg-slate-800 border-t border-gray-200 dark:border-slate-600"> 
                            <p class="text-xs font-medium text-gray-700 dark:text-gray-300 truncate">${file.name}</p> 
                            <p class="text-xs text-gray-500 dark:text-gray-400 mt-1">${(file.size / 1024).toFixed(2)} KB</p> 
                        </div> 
                    `; 
                    previewContainer.appendChild(previewDiv); 
                }; 
                reader.readAsDataURL(file); 
            }); 
        } 

        function removeImage(index) { 
            const fileInput = document.getElementById('imageAttachments'); 
            const dataTransfer = new DataTransfer(); 
            const files = fileInput.files; 

            Array.from(files).forEach((file, i) => { 
                if (i !== index) { 
                    dataTransfer.items.add(file); 
                } 
            }); 

            fileInput.files = dataTransfer.files; 
            handleImageSelect(); 
        } 

    </script> 

    <script src="<?= htmlspecialchars(ASSETS_URL) ?>/js/protect_pages.js"></script>
</body> 
</html>