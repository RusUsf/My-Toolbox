using System;
using System.Collections.Generic;

namespace Hospital_CRUD_API1.Models;

public partial class Doctor
{
    public int Id { get; set; }

    public string Name { get; set; } = null!;

    public string? Designation { get; set; }

    public string? Specialization { get; set; }

    public virtual ICollection<Treatment> Treatments { get; set; } = new List<Treatment>();
}
