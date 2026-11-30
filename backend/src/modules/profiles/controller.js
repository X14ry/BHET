'use strict';

const service = require('./service');
const photoService = require('./photoService');

async function getMe(req, res) {
  res.json({ data: await service.getMe(req.user.id) });
}

async function updateProfile(req, res) {
  res.json({ data: await service.updateProfile(req.user.id, req.body) });
}

async function setInterests(req, res) {
  res.json({ data: await service.setInterests(req.user.id, req.body.interestIds) });
}

async function addPhoto(req, res) {
  res.status(201).json({ data: await photoService.addPhoto(req.user.id, req.file) });
}

async function deletePhoto(req, res) {
  await photoService.deletePhoto(req.user.id, req.params.id);
  res.status(204).end();
}

async function reorderPhotos(req, res) {
  res.json({ data: await photoService.reorderPhotos(req.user.id, req.body.photoIds) });
}

module.exports = { getMe, updateProfile, setInterests, addPhoto, deletePhoto, reorderPhotos };
