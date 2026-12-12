using System;
using System.Collections.Generic;

namespace Hospital_CRUD_API1.Models;

public partial class Examination
{
    public int Id { get; set; }

    public string Name { get; set; } = null!;

    public int Price { get; set; }

    public virtual ICollection<PatientExamination> PatientExaminations { get; set; } = new List<PatientExamination>();
}
