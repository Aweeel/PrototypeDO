<?php

// Load sidebar function definitions
require_once __DIR__ . '/functions.php';

// Get current page for highlighting
$currentPath = parse_url($_SERVER['REQUEST_URI'] ?? '', PHP_URL_PATH) ?: ($_SERVER['PHP_SELF'] ?? '');
$currentPage = basename($currentPath);

// Default to Dashboard if nothing else is set
if (empty($currentPage) || $currentPage === 'index.php') {
    $currentPage = 'doDashboard.php';
}

// Determine user role (fallback to 'do')
$role = $_SESSION['user_role'] ?? 'do';

// Format role for display (capitalize and replace underscores)
$displayRole = ucwords(str_replace('_', ' ', $role));

// Fetch sidebar items
$sidebarItems = get_sidebar_items($role);

$homeUrl = !empty($sidebarItems[0]['path']) 
    ? $sidebarItems[0]['path'] 
    : (BASE_URL . '/modules/login/login.php');

$teacherSubrole = $_SESSION['teacher_subrole'] ?? ($_SESSION['user']['teacher_subrole'] ?? null);
$manualFilename = match (true) {
    $role === 'system_manager' => 'STI DOMS - System Manager User Manual.pdf',
    $role === 'discipline_office' || $role === 'do' => 'STI DOMS - Discipline Office User Manual.pdf',
    $role === 'student' => 'STI DOMS - Student User Manual.pdf',
    $role === 'teacher' && $teacherSubrole === 'department_head' => 'STI DOMS - Department Head User Manual.pdf',
    $role === 'teacher' => 'STI DOMS - Teacher User Manual.pdf',
    $role === 'security' => 'STI DOMS – Security User Manual.pdf',
    default => null,
};
$manualUrl = $manualFilename === null
    ? null
    : ASSETS_URL . '/PDF/' . rawurlencode($manualFilename);

// Set badge letters based on role
switch ($role) {
    case 'system_manager':
        $badgeShort = 'SM';
        break;
    case 'discipline_office':
        $badgeShort = 'DO';
        break;
    case 'teacher':
        $badgeShort = 'TC';
        break;
    case 'security':
        $badgeShort = 'SC';
        break;
    case 'student':
        $badgeShort = 'ST';
        break;
    default:
        $badgeShort = 'DO';
        break;
}
?>

<aside id="sidebar" 
       class="w-64 flex flex-col fixed top-0 left-0 h-screen border-r border-slate-700 dark:border-gray-800
              max-h-[100dvh] overflow-hidden bg-[#1E2B3B] dark:bg-[#030712] text-white z-40
              -translate-x-full md:translate-x-0 transition-transform duration-300 ease-in-out">

    <!-- Logo -->
    <div class="justify-center pt-2 flex items-center space-x-3">
    <a href="<?= htmlspecialchars($homeUrl) ?>" 
       class="transition-transform duration-150 hover:scale-105 active:scale-95 focus:outline-none">
        <img src="<?= htmlspecialchars(ASSETS_URL) ?>/images/logos/STI-logo.png" 
             alt="STI Logo - Home" 
             class="w-30 h-auto" />
    </a>
</div>

    <!-- Department Badge -->
    <div class="px-4 pt-2 justify-center flex items-center space-x-2 mx-4 mb-4">
        <span class="text-blue-900 font-bold text-xl bg-yellow-400 p-2 rounded">
            <?= htmlspecialchars($badgeShort) ?>
        </span>
        <span class="text-white text-md px-2 py-1">
            <?= htmlspecialchars($displayRole) ?>
        </span>
    </div>

    <!-- Navigation -->
    <nav class="flex-1 min-h-0 px-3 py-1 space-y-1 overflow-hidden">
        <?php foreach ($sidebarItems as $item):
            $itemPath = parse_url($item['path'], PHP_URL_PATH) ?: $item['path'];
            $itemQuery = [];
            parse_str(parse_url($item['path'], PHP_URL_QUERY) ?: '', $itemQuery);
            $isActive = basename($itemPath) === $currentPage
                && (!isset($itemQuery['severity']) || ($itemQuery['severity'] ?? '') === ($_GET['severity'] ?? 'Major'));
            ?>
            <a href="<?= htmlspecialchars($item['path']) ?>" title="<?= htmlspecialchars($item['tooltip'] ?? $item['label']) ?>" class="flex items-center px-3 py-2 rounded-lg transition-all duration-150 active:scale-95 hover:shadow-sm
                      <?= $isActive
                          ? 'bg-blue-600 hover:bg-blue-700 dark:bg-blue-700 dark:hover:bg-blue-600 text-white'
                          : 'text-gray-300 hover:bg-[#33475F] dark:hover:bg-slate-700' ?>">
                <img src="<?= htmlspecialchars(ASSETS_URL) ?>/images/icons/<?= htmlspecialchars($item['icon']) ?>"
                    alt="<?= htmlspecialchars($item['label']) ?> icon" class="w-5 h-5 flex-shrink-0" />
                <span class="px-3"><?= htmlspecialchars($item['label']) ?></span>
            </a>
        <?php endforeach; ?>
    </nav>

<?php if ($manualUrl !== null): ?>
    <div class="flex-shrink-0 px-4 pb-2">
        <a href="<?= htmlspecialchars($manualUrl) ?>"
           target="_blank"
           rel="noopener noreferrer"
           class="w-full flex items-center justify-start space-x-2
                  bg-transparent hover:bg-[#33475F]
                  text-gray-300 hover:text-white
                  font-medium py-2 px-4 rounded-lg
                  transition-all duration-200 active:scale-95">
            <span aria-hidden="true"
                  class="w-5 h-5 rounded-full border-2 border-current flex items-center justify-center text-sm font-bold leading-none">?</span>
            <span class="sr-only">User Manual icon</span>
            <span>User Manual</span>
        </a>
    </div>
<?php endif; ?>

    <!-- Log Out Button -->
    <div id="sidebarLogout"
         class="flex-shrink-0 p-4 border-t border-[#374151] dark:border-gray-800">
        <a href="<?= htmlspecialchars(BASE_URL) ?>/modules/login/logout.php" data-logout-link class="w-full flex items-center justify-center space-x-2 
                  bg-[#33475F] hover:bg-[#991B1B] 
                  dark:bg-[#111827] dark:hover:bg-[#7F1D1D] 
                  text-white font-medium py-2 px-4 rounded-lg 
                  transition-all duration-200 active:scale-95 hover:shadow-sm">
            <img src="<?= htmlspecialchars(ASSETS_URL) ?>/images/icons/Log-Out-icon.png" alt="Logout icon" class="w-5 h-5" />
            <span>Log Out</span>
        </a>
    </div>

</aside>

<div id="globalSidebarOverlay"
     onclick="toggleSidebar()"
     class="fixed inset-0 z-[35] hidden bg-black/50 md:hidden transition-opacity"
     aria-hidden="true"></div>

<style>
    :root {
        --app-viewport-height: 100vh;
    }

    @supports (height: 100dvh) {
        :root {
            --app-viewport-height: 100dvh;
        }
    }

    html,
    body {
        overflow-x: clip;
    }

    :root {
        color-scheme: light;
    }

    :root.dark,
    html.dark {
        color-scheme: dark;
    }

    @layer base {
        :root {
            color-scheme: light;
            --field-bg: #fff;
            --field-fg: #111827;
            --line: #e2e8f0;
        }

        :root.dark,
        :root[data-theme="dark"] {
            color-scheme: dark;
            --field-bg: #1e293b;
            --field-fg: #e5e7eb;
            --line: #334155;
        }

        :where(input:not([type="checkbox"]):not([type="radio"]):not([type="hidden"]):not([type="range"]):not([type="file"]):not([type="color"]):not([type="button"]):not([type="submit"]), select, textarea) {
            -webkit-appearance: none;
            appearance: none;
            font: inherit;
            background-color: var(--field-bg);
            color: var(--field-fg);
        }

        body select:not([multiple]) {
            padding-right: 2.75rem !important;
            background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 20 20' fill='none' stroke='%234b5563' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='m6 8 4 4 4-4'/%3E%3C/svg%3E");
            background-repeat: no-repeat;
            background-position: right 0.5rem center;
            background-size: 0.875rem;
        }

        .dark body select:not([multiple]) {
            background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 20 20' fill='none' stroke='%23cbd5e1' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='m6 8 4 4 4-4'/%3E%3C/svg%3E");
        }

        input:disabled,
        textarea:disabled {
            opacity: .6;
            -webkit-text-fill-color: currentColor;
        }

        *,
        ::after,
        ::before {
            border-color: var(--line);
        }
    }

    input[type="date"],
    input[type="time"],
    input[type="datetime-local"] {
        display: block;
        width: 100%;
        min-height: 2.75rem;
    }

    input[type="date"]::-webkit-date-and-time-value,
    input[type="time"]::-webkit-date-and-time-value,
    input[type="datetime-local"]::-webkit-date-and-time-value {
        text-align: left;
        color: inherit;
    }

    #sidebar {
        max-height: var(--app-viewport-height);
    }

    input,
    select,
    textarea,
    button {
        -webkit-tap-highlight-color: transparent;
    }

    input:not([type="checkbox"]):not([type="radio"]):not([type="hidden"]),
    select,
    textarea {
        color-scheme: light;
        -webkit-text-size-adjust: 100%;
    }

    .dark input:not([type="checkbox"]):not([type="radio"]):not([type="hidden"]),
    .dark select,
    .dark textarea {
        color-scheme: dark;
    }

    @media (max-width: 767px) {
        html,
        body {
            min-height: 100%;
            overflow-y: auto;
            -webkit-overflow-scrolling: touch;
        }

        body > .app-shell,
        body > .flex.h-screen,
        body > .flex.h-screen.overflow-hidden {
            height: auto !important;
            min-height: var(--app-viewport-height);
            overflow: visible !important;
        }

        body > .app-shell > .flex-1.overflow-y-auto,
        body > .flex.h-screen > .flex-1.overflow-y-auto,
        body > .flex.h-screen.overflow-hidden > .flex-1.overflow-y-auto {
            min-height: var(--app-viewport-height);
            overflow: visible !important;
            -webkit-overflow-scrolling: touch;
        }

        .flex-1 {
            min-width: 0;
        }

        input:not([type="checkbox"]):not([type="radio"]):not([type="hidden"]),
        select,
        textarea {
            min-height: 2.75rem;
            font-size: 1rem;
        }

        #sidebar {
            display: grid;
            grid-template-rows: auto auto minmax(0, 1fr) auto;
            transform: translateX(-100%);
            height: var(--app-viewport-height);
            max-height: none;
            overflow: hidden;
            padding-bottom: env(safe-area-inset-bottom);
        }

        #sidebarLogout {
            position: relative;
            flex-shrink: 0;
            padding-bottom: calc(1rem + env(safe-area-inset-bottom));
        }

        #sidebar nav {
            overflow: hidden;
            min-height: 0;
        }

        .dark #sidebarLogout {
            background: #030712;
        }

        #sidebar.translate-x-0 {
            transform: translateX(0);
        }

        #globalSidebarOverlay {
            display: none;
        }

        #globalSidebarOverlay:not(.hidden) {
            display: block;
        }

        html.sidebar-open,
        body.sidebar-open {
            overflow: hidden;
            overscroll-behavior: none;
        }

        [class~="md:ml-64"] {
            margin-left: 0 !important;
        }

        .ml-64 {
            margin-left: 0 !important;
        }

        main.p-8 {
            padding: 5rem 1rem 1rem !important;
        }

        table {
            display: table;
            box-sizing: border-box;
            max-width: none;
            table-layout: auto !important;
            white-space: nowrap;
        }

        .overflow-x-auto > table {
            width: max-content;
            min-width: 100%;
        }

        [data-table-controls] {
            margin: 0;
            transform: none !important;
        }

        [data-table-controls] th,
        [data-table-controls] td {
            box-sizing: border-box;
        }
    }
</style>

<script>
    window.toggleSidebar = window.toggleSidebar || function () {
        const sidebar = document.getElementById('sidebar');
        const overlay = document.getElementById('globalSidebarOverlay');
        if (!sidebar) return;

        const isOpen = sidebar.classList.toggle('translate-x-0');
        sidebar.classList.toggle('-translate-x-full', !isOpen);
        if (overlay) {
            overlay.classList.toggle('hidden', !isOpen);
            overlay.setAttribute('aria-hidden', String(!isOpen));
        }
        document.documentElement.classList.toggle('sidebar-open', isOpen);
        document.body.classList.toggle('sidebar-open', isOpen);
    };
</script>
