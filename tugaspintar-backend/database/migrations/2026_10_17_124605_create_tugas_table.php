<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('tugas', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            
            $table->string('mata_kuliah_id')->nullable(); 
            $table->string('judul');
            $table->text('deskripsi')->nullable();
            $table->string('tanggal_deadline')->nullable();
            $table->string('waktu_deadline')->nullable();
            $table->string('pengingat')->nullable();
            $table->string('prioritas')->default('Sedang');
            $table->string('status')->default('Belum Selesai');
            $table->string('sumber')->nullable();
            
            // Kolom untuk fitur upload foto dan laporan
            $table->text('bukti_laporan')->nullable();
            $table->string('bukti_foto')->nullable();
            
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('tugas');
    }
};