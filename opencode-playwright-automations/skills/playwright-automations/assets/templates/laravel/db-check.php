<?php

/**
 * Optional Laravel helper: preflight checks before running Playwright
 * capture / API CRUD tests — table row counts, seeded admin/settings,
 * writable paths, .env + APP_KEY presence.
 *
 * Copy to scripts/db-check.php in the Laravel project, then run:
 *   php scripts/db-check.php
 *
 * Env overrides:
 *   DB_CHECK_TABLES  comma-separated table list (replaces the default below)
 *   DB_CHECK_ADMIN_ROLE  role value for the admin lookup (default: admin)
 *
 * Missing tables/models are reported per-item instead of aborting, so the
 * script still works on projects with a different schema.
 */

$appPath = __DIR__ . '/../bootstrap/app.php';
if (!file_exists($appPath) || !file_exists(__DIR__ . '/../vendor/autoload.php')) {
    fwrite(STDERR, "Not a Laravel project root (bootstrap/app.php / vendor/autoload.php missing). Aborting.\n");
    exit(1);
}

require __DIR__ . '/../vendor/autoload.php';
$app = require $appPath;
$app->make(\Illuminate\Contracts\Console\Kernel::class)->bootstrap();

$defaultTables = ['users', 'products', 'categories', 'services', 'team_members', 'testimonials', 'faqs', 'site_settings', 'orders', 'contact_messages', 'email_configs', 'notification_settings'];
$tablesEnv = getenv('DB_CHECK_TABLES');
$tables = $tablesEnv ? array_filter(array_map('trim', explode(',', $tablesEnv))) : $defaultTables;

echo "\n=== DB Table Row Counts ===\n";
foreach ($tables as $table) {
    try {
        $count = \Illuminate\Support\Facades\DB::table($table)->count();
        printf("  %-30s %5d rows\n", $table, $count);
    } catch (\Throwable $e) {
        echo "  {$table}: ERROR - " . $e->getMessage() . "\n";
    }
}

echo "\n=== Key Checks ===\n";

$adminRole = getenv('DB_CHECK_ADMIN_ROLE') ?: 'admin';
try {
    if (class_exists(\App\Models\User::class) && \Illuminate\Support\Facades\Schema::hasColumn('users', 'role')) {
        $admin = \App\Models\User::where('role', $adminRole)->first();
        echo "  Admin ({$adminRole}) user: " . ($admin ? "OK  {$admin->email}" : "MISSING") . "\n";
    } else {
        echo "  Admin ({$adminRole}) user: SKIPPED (no App\\Models\\User or users.role column)\n";
    }
} catch (\Throwable $e) {
    echo "  Admin ({$adminRole}) user: ERROR - {$e->getMessage()}\n";
}

try {
    if (class_exists(\App\Models\SiteSetting::class)) {
        $settings = \App\Models\SiteSetting::first();
        $label = $settings ? ($settings->company_name ?? ('id ' . $settings->id)) : null;
        echo "  Site settings:    " . ($settings ? "OK  {$label}" : "MISSING") . "\n";
    } else {
        echo "  Site settings:    SKIPPED (no App\\Models\\SiteSetting)\n";
    }
} catch (\Throwable $e) {
    echo "  Site settings:    ERROR - {$e->getMessage()}\n";
}

echo "  storage writable: " . (is_writable(storage_path()) ? "OK" : "NOT WRITABLE") . "\n";
echo "  bootstrap/cache:  " . (is_writable(base_path('bootstrap/cache')) ? "OK" : "NOT WRITABLE") . "\n";
echo "  .env exists:      " . (file_exists(base_path('.env')) ? "OK" : "MISSING") . "\n";
echo "  APP_KEY set:      " . (!empty(config('app.key')) ? "OK" : "MISSING") . "\n";
