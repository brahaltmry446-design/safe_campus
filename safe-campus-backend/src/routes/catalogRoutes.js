const express = require("express");
const prisma = require("../prisma");

const router = express.Router();

// Available campus locations for authenticated users.
router.get("/locations", async (req, res) => {
  try {
    const locations = await prisma.lOCATION.findMany({
      orderBy: {
        BuildingName: "asc",
      },
    });

    return res.json({ locations });
  } catch (error) {
    console.error("Get locations failed:", error);
    return res.status(500).json({
      message: "Failed to load locations",
    });
  }
});

// Available hazard categories for authenticated users.
router.get("/categories", async (req, res) => {
  try {
    const categories = await prisma.hAZARD_CATEGORY.findMany({
      orderBy: {
        CategoryName: "asc",
      },
    });

    return res.json({ categories });
  } catch (error) {
    console.error("Get categories failed:", error);
    return res.status(500).json({
      message: "Failed to load categories",
    });
  }
});

module.exports = router;
