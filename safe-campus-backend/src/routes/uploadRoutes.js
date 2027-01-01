 const express = require('express');
 const cloudinary = require('../utils/cloudinary');
 const { Readable } = require('stream');
 const upload = require('../middleware/uploadMiddleware');

 const router = express.Router();

 router.post('/', (req, res) => {
     upload.single('image')(req, res, async (error) => {
         if (error) {
             return res.status(400).json({
                 message: error.message || 'Invalid image upload',
             });
         }

         if (!req.file) {
             return res.status(400).json({
                 message: 'Image file is required',
             });
         }

         try {
             const result = await new Promise((resolve, reject) => {
                 const stream = cloudinary.uploader.upload_stream(
                     {
                         folder: 'salamtak',
                         resource_type: 'image',
                     },
                     (uploadError, uploadResult) => {
                         if (uploadError) {
                             return reject(uploadError);
                         }

                         resolve(uploadResult);
                     }
                 );

                 Readable.from(req.file.buffer).pipe(stream);
             });

             return res.status(201).json({
                 imageUrl: result.secure_url,
             });
         } catch (uploadError) {
             console.error('Image upload failed:', uploadError.http_code, uploadError.message);

             return res.status(500).json({
                 message: 'Failed to upload image',
             });
         }
     });
 });

 module.exports = router;