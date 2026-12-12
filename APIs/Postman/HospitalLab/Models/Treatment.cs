using System;
using System.Collections.Generic;

namespace Hospital_CRUD_API1.Models;

public partial class Treatment
{
    public int Id { get; set; }

    public int? PatientId { get; set; }

    public int? DoctorId { get; set; }

    public string? Remarks { get; set; }

    public virtual Doctor? Doctor { get; set; }

    public virtual Patient? Patient { get; set; }
}
