using System;
using System.Collections.Generic;
using Microsoft.EntityFrameworkCore;

namespace Hospital_CRUD_API1.Models;

public partial class HospitalContext : DbContext
{
    public HospitalContext()
    {
    }

    public HospitalContext(DbContextOptions<HospitalContext> options)
        : base(options)
    {
    }

    public virtual DbSet<Doctor> Doctors { get; set; }

    public virtual DbSet<Examination> Examinations { get; set; }

    public virtual DbSet<Patient> Patients { get; set; }

    public virtual DbSet<PatientExamination> PatientExaminations { get; set; }

    public virtual DbSet<PatientVisit> PatientVisits { get; set; }

    public virtual DbSet<Treatment> Treatments { get; set; }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Doctor>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PK__Doctors__3214EC077DD076C6");

            entity.Property(e => e.Designation)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("designation");
            entity.Property(e => e.Name)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("name");
            entity.Property(e => e.Specialization)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("specialization");
        });

        modelBuilder.Entity<Examination>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PK__Examinat__3214EC07F1061D41");

            entity.Property(e => e.Name)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("name");
            entity.Property(e => e.Price).HasColumnName("price");
        });

        modelBuilder.Entity<Patient>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PK__Patients__3214EC07D4E6AC16");

            entity.HasIndex(e => e.Gender, "pat_gender");

            entity.Property(e => e.Age).HasColumnName("age");
            entity.Property(e => e.BloodGroup)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("blood_group");
            entity.Property(e => e.Gender)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("gender");
            entity.Property(e => e.Name)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("name");
            entity.Property(e => e.Phone).HasColumnName("phone");
        });

        modelBuilder.Entity<PatientExamination>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PK__Patient___3213E83FFD6DD047");

            entity.ToTable("Patient_Examination");

            entity.Property(e => e.Id).HasColumnName("id");
            entity.Property(e => e.ExaminationId).HasColumnName("examination_id");
            entity.Property(e => e.PatientId).HasColumnName("patient_id");
            entity.Property(e => e.Result)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("result");

            entity.HasOne(d => d.Examination).WithMany(p => p.PatientExaminations)
                .HasForeignKey(d => d.ExaminationId)
                .HasConstraintName("FK__Patient_E__exami__2E1BDC42");

            entity.HasOne(d => d.Patient).WithMany(p => p.PatientExaminations)
                .HasForeignKey(d => d.PatientId)
                .HasConstraintName("FK__Patient_E__patie__2D27B809");
        });

        modelBuilder.Entity<PatientVisit>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PK__Patient___3213E83FDE4EF982");

            entity.ToTable("Patient_Visits");

            entity.Property(e => e.Id).HasColumnName("id");
            entity.Property(e => e.PatientId).HasColumnName("patient_id");
            entity.Property(e => e.VisitTime)
                .HasColumnType("datetime")
                .HasColumnName("visit_time");

            entity.HasOne(d => d.Patient).WithMany(p => p.PatientVisits)
                .HasForeignKey(d => d.PatientId)
                .HasConstraintName("FK__Patient_V__patie__2A4B4B5E");
        });

        modelBuilder.Entity<Treatment>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PK__Treatmen__3213E83F25B7AB3E");

            entity.ToTable("Treatment");

            entity.Property(e => e.Id).HasColumnName("id");
            entity.Property(e => e.DoctorId).HasColumnName("doctor_id");
            entity.Property(e => e.PatientId).HasColumnName("patient_id");
            entity.Property(e => e.Remarks)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("remarks");

            entity.HasOne(d => d.Doctor).WithMany(p => p.Treatments)
                .HasForeignKey(d => d.DoctorId)
                .HasConstraintName("FK__Treatment__docto__31EC6D26");

            entity.HasOne(d => d.Patient).WithMany(p => p.Treatments)
                .HasForeignKey(d => d.PatientId)
                .HasConstraintName("FK__Treatment__patie__30F848ED");
        });

        OnModelCreatingPartial(modelBuilder);
    }

    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
}
