<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Tugas extends Model
{
    use HasFactory;

    protected $table = 'tugas';

    protected $fillable = [
        'user_id', 'mata_kuliah_id', 'judul', 'deskripsi', 'tanggal_deadline', 
        'waktu_deadline', 'pengingat', 'prioritas', 'status', 'sumber', 
        'bukti_laporan', 'bukti_foto'
    ];
}