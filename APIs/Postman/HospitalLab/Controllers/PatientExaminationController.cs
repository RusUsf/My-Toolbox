using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Hospital_CRUD_API1.Models;

namespace Hospital_CRUD_API1.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    public class PatientExaminationController : ControllerBase
    {
        private readonly HospitalContext _context;

        public PatientExaminationController(HospitalContext context)
        {
            _context = context;
        }

        // GET: api/PatientExamination
        [HttpGet]
        public async Task<ActionResult<IEnumerable<PatientExamination>>> GetPatientExaminations()
        {
          if (_context.PatientExaminations == null)
          {
              return NotFound();
          }
            return await _context.PatientExaminations.ToListAsync();
        }

        // GET: api/PatientExamination/5
        [HttpGet("{id}")]
        public async Task<ActionResult<PatientExamination>> GetPatientExamination(int id)
        {
          if (_context.PatientExaminations == null)
          {
              return NotFound();
          }
            var patientExamination = await _context.PatientExaminations.FindAsync(id);

            if (patientExamination == null)
            {
                return NotFound();
            }

            return patientExamination;
        }

        // PUT: api/PatientExamination/5
        // To protect from overposting attacks, see https://go.microsoft.com/fwlink/?linkid=2123754
        [HttpPut("{id}")]
        public async Task<IActionResult> PutPatientExamination(int id, PatientExamination patientExamination)
        {
            if (id != patientExamination.Id)
            {
                return BadRequest();
            }

            _context.Entry(patientExamination).State = EntityState.Modified;

            try
            {
                await _context.SaveChangesAsync();
            }
            catch (DbUpdateConcurrencyException)
            {
                if (!PatientExaminationExists(id))
                {
                    return NotFound();
                }
                else
                {
                    throw;
                }
            }

            return NoContent();
        }

        // POST: api/PatientExamination
        // To protect from overposting attacks, see https://go.microsoft.com/fwlink/?linkid=2123754
        [HttpPost]
        public async Task<ActionResult<PatientExamination>> PostPatientExamination(PatientExamination patientExamination)
        {
          if (_context.PatientExaminations == null)
          {
              return Problem("Entity set 'HospitalContext.PatientExaminations'  is null.");
          }
            _context.PatientExaminations.Add(patientExamination);
            await _context.SaveChangesAsync();

            return CreatedAtAction("GetPatientExamination", new { id = patientExamination.Id }, patientExamination);
        }

        // DELETE: api/PatientExamination/5
        [HttpDelete("{id}")]
        public async Task<IActionResult> DeletePatientExamination(int id)
        {
            if (_context.PatientExaminations == null)
            {
                return NotFound();
            }
            var patientExamination = await _context.PatientExaminations.FindAsync(id);
            if (patientExamination == null)
            {
                return NotFound();
            }

            _context.PatientExaminations.Remove(patientExamination);
            await _context.SaveChangesAsync();

            return NoContent();
        }

        private bool PatientExaminationExists(int id)
        {
            return (_context.PatientExaminations?.Any(e => e.Id == id)).GetValueOrDefault();
        }
    }
}
