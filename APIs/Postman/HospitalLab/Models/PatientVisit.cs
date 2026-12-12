using System;
using System.Collections.Generic;

namespace Hospital_CRUD_API1.Models;

public partial class PatientVisit
{
    public int Id { get; set; }

    public int? PatientId { get; set; }

    public DateTime VisitTime { get; set; }

    public virtual Patient? Patient { get; set; }
}
