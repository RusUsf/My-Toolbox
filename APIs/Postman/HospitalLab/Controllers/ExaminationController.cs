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
    public class ExaminationController : ControllerBase
    {
        private readonly HospitalContext _context;

        public ExaminationController(HospitalContext context)
        {
            _context = context;
        }

        // GET: api/Examination
        [HttpGet]
        public async Task<ActionResult<IEnumerable<Examination>>> GetExaminations()
        {
          if (_context.Examinations == null)
          {
              return NotFound();
          }
            return await _context.Examinations.ToListAsync();
        }

        // GET: api/Examination/5
        [HttpGet("{id}")]
        public async Task<ActionResult<Examination>> GetExamination(int id)
        {
          if (_context.Examinations == null)
          {
              return NotFound();
          }
            var examination = await _context.Examinations.FindAsync(id);

            if (examination == null)
            {
                return NotFound();
            }

            return examination;
        }

        // PUT: api/Examination/5
        // To protect from overposting attacks, see https://go.microsoft.com/fwlink/?linkid=2123754
        [HttpPut("{id}")]
        public async Task<IActionResult> PutExamination(int id, Examination examination)
        {
            if (id != examination.Id)
            {
                return BadRequest();
            }

            _context.Entry(examination).State = EntityState.Modified;

            try
            {
                await _context.SaveChangesAsync();
            }
            catch (DbUpdateConcurrencyException)
            {
                if (!ExaminationExists(id))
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

        // POST: api/Examination
        // To protect from overposting attacks, see https://go.microsoft.com/fwlink/?linkid=2123754
        [HttpPost]
        public async Task<ActionResult<Examination>> PostExamination(Examination examination)
        {
          if (_context.Examinations == null)
          {
              return Problem("Entity set 'HospitalContext.Examinations'  is null.");
          }
            _context.Examinations.Add(examination);
            await _context.SaveChangesAsync();

            return CreatedAtAction("GetExamination", new { id = examination.Id }, examination);
        }

        // DELETE: api/Examination/5
        [HttpDelete("{id}")]
        public async Task<IActionResult> DeleteExamination(int id)
        {
            if (_context.Examinations == null)
            {
                return NotFound();
            }
            var examination = await _context.Examinations.FindAsync(id);
            if (examination == null)
            {
                return NotFound();
            }

            _context.Examinations.Remove(examination);
            await _context.SaveChangesAsync();

            return NoContent();
        }

        private bool ExaminationExists(int id)
        {
            return (_context.Examinations?.Any(e => e.Id == id)).GetValueOrDefault();
        }
    }
}
