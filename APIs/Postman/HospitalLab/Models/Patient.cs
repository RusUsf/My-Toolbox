using System;
using System.Collections.Generic;

namespace Hospital_CRUD_API1.Models;

public partial class Patient
{
    public int Id { get; set; }

    public string Name { get; set; } = null!;

    public int Age { get; set; }

    public string Gender { get; set; } = null!;

    public string? BloodGroup { get; set; }

    public long? Phone { get; set; }

    public virtual ICollection<PatientExamination> PatientExaminations { get; set; } = new List<PatientExamination>();

    public virtual ICollection<PatientVisit> PatientVisits { get; set; } = new List<PatientVisit>();

    public virtual ICollection<Treatment> Treatments { get; set; } = new List<Treatment>();
}
