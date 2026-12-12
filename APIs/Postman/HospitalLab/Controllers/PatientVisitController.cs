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
    public class PatientVisitController : ControllerBase
    {
        private readonly HospitalContext _context;

        public PatientVisitController(HospitalContext context)
        {
            _context = context;
        }

        // GET: api/PatientVisit
        [HttpGet]
        public async Task<ActionResult<IEnumerable<PatientVisit>>> GetPatientVisits()
        {
          if (_context.PatientVisits == null)
          {
              return NotFound();
          }
            return await _context.PatientVisits.ToListAsync();
        }

        // GET: api/PatientVisit/5
        [HttpGet("{id}")]
        public async Task<ActionResult<PatientVisit>> GetPatientVisit(int id)
        {
          if (_context.PatientVisits == null)
          {
              return NotFound();
          }
            var patientVisit = await _context.PatientVisits.FindAsync(id);

            if (patientVisit == null)
            {
                return NotFound();
            }

            return patientVisit;
        }

        // PUT: api/PatientVisit/5
        // To protect from overposting attacks, see https://go.microsoft.com/fwlink/?linkid=2123754
        [HttpPut("{id}")]
        public async Task<IActionResult> PutPatientVisit(int id, PatientVisit patientVisit)
        {
            if (id != patientVisit.Id)
            {
                return BadRequest();
            }

            _context.Entry(patientVisit).State = EntityState.Modified;

            try
            {
                await _context.SaveChangesAsync();
            }
            catch (DbUpdateConcurrencyException)
            {
                if (!PatientVisitExists(id))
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

        // POST: api/PatientVisit
        // To protect from overposting attacks, see https://go.microsoft.com/fwlink/?linkid=2123754
        [HttpPost]
        public async Task<ActionResult<PatientVisit>> PostPatientVisit(PatientVisit patientVisit)
        {
          if (_context.PatientVisits == null)
          {
              return Problem("Entity set 'HospitalContext.PatientVisits'  is null.");
          }
            _context.PatientVisits.Add(patientVisit);
            await _context.SaveChangesAsync();

            return CreatedAtAction("GetPatientVisit", new { id = patientVisit.Id }, patientVisit);
        }

        // DELETE: api/PatientVisit/5
        [HttpDelete("{id}")]
        public async Task<IActionResult> DeletePatientVisit(int id)
        {
            if (_context.PatientVisits == null)
            {
                return NotFound();
            }
            var patientVisit = await _context.PatientVisits.FindAsync(id);
            if (patientVisit == null)
            {
                return NotFound();
            }

            _context.PatientVisits.Remove(patientVisit);
            await _context.SaveChangesAsync();

            return NoContent();
        }

        private bool PatientVisitExists(int id)
        {
            return (_context.PatientVisits?.Any(e => e.Id == id)).GetValueOrDefault();
        }
    }
}
