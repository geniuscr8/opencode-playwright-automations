<?php

/**
 * Optional Laravel helper: create (or verify) a test customer user for
 * screenshot/video capture and API CRUD tests.
 *
 * Copy to scripts/create-test-user.php in the Laravel project, then run:
 *   php scripts/create-test-user.php
 *
 * Env overrides (never commit real passwords):
 *   TEST_USER_EMAIL     default testuser@example.com
 *   TEST_USER_PASSWORD  default testpass123  (local dev only — always override)
 *   TEST_USER_NAME      default Test User
 *   TEST_USER_ROLE      default customer
 *
 * Generalization notes: guards against non-Laravel targets, adapts to
 * models without a `role` column, and uses the project's configured
 * User model + password hashing.
 */

$appPath = __DIR__ . '/../bootstrap/app.php';
if (!file_exists($appPath) || !file_exists(__DIR__ . '/../vendor/autoload.php')) {
    fwrite(STDERR, "Not a Laravel project root (bootstrap/app.php / vendor/autoload.php missing). Aborting.\n");
    exit(1);
}

require __DIR__ . '/../vendor/autoload.php';
$app = require $appPath;
$app->make(\Illuminate\Contracts\Console\Kernel::class)->bootstrap();

$email = getenv('TEST_USER_EMAIL') ?: 'testuser@example.com';
$password = getenv('TEST_USER_PASSWORD') ?: 'testpass123';
$name = getenv('TEST_USER_NAME') ?: 'Test User';
$role = getenv('TEST_USER_ROLE') ?: 'customer';

if (!class_exists(\App\Models\User::class)) {
    fwrite(STDERR, "App\\Models\\User not found — adjust the model class in this template.\n");
    exit(1);
}

$existing = \App\Models\User::where('email', $email)->first();
if ($existing) {
    echo "User already exists: {$email} (id {$existing->id})\n";
    exit(0);
}

$user = \App\Models\User::create([
    'name' => $name,
    'email' => $email,
    'password' => bcrypt($password),
]);

// Only set role when the users table actually has the column.
try {
    if (\Illuminate\Support\Facades\Schema::hasColumn('users', 'role')) {
        $user->role = $role;
        $user->save();
    }
} catch (\Throwable $e) {
    echo "Warning: could not set role ({$e->getMessage()})\n";
}

echo "Test user created: {$email}\n";
