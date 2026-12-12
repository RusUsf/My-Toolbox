using System;
using System.Collections.Generic;

namespace Hospital_CRUD_API1.Models;

public partial class PatientExamination
{
    public int Id { get; set; }

    public int? PatientId { get; set; }

    public int? ExaminationId { get; set; }

    public string? Result { get; set; }

    public virtual Examination? Examination { get; set; }

    public virtual Patient? Patient { get; set; }
}
