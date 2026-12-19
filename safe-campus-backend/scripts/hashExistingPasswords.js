require('dotenv').config();

const prisma = require('../src/prisma');
const { hashPassword } = require('../src/utils/password');

const applyChanges = process.argv.includes('--apply');

const models = [
  {
    name: 'Students',
    model: prisma.sTUDENT,
    idField: 'StudentID',
  },
  {
    name: 'Supervisors',
    model: prisma.sUPERVISOR,
    idField: 'SupervisorID',
  },
  {
    name: 'Technicians',
    model: prisma.tECHNICIAN,
    idField: 'EmployeeID',
  },
];

function isHashed(password) {
  return /^\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53}$/.test(
    password
  );
}

async function main() {
  const updates = [];
  const summary = [];

  for (const item of models) {
    const users = await item.model.findMany({
      select: {
        [item.idField]: true,
        Password: true,
      },
    });

    let pending = 0;
    let skipped = 0;

    for (const user of users) {
      if (isHashed(user.Password)) {
        skipped++;
        continue;
      }

      if (
        typeof user.Password !== 'string' ||
        user.Password.length === 0 ||
        Buffer.byteLength(user.Password, 'utf8') > 72
      ) {
        throw new Error(
          `Invalid password in ${item.name}`
        );
      }

      pending++;

      if (applyChanges) {
        const hashed = await hashPassword(user.Password);

        updates.push(
          item.model.update({
            where: {
              [item.idField]: user[item.idField],
            },
            data: {
              Password: hashed,
            },
          })
        );
      }
    }

    summary.push({
      Model: item.name,
      Total: users.length,
      Pending: pending,
      AlreadyHashed: skipped,
    });
  }

  console.table(summary);

  if (!applyChanges) {
    console.log('Preview only. No data was modified.');
    return;
  }

  if (updates.length > 0) {
    await prisma.$transaction(updates);
  }

  console.log(
    `Successfully hashed ${updates.length} passwords.`
  );
}

main()
  .catch(() => {
    console.error('Password migration failed.');
    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect();
  });